// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {MockLPToken} from "../../src/mocks/MockLPToken.sol";
import {IDexLiquidityAdapter} from "../../src/interfaces/IDexLiquidityAdapter.sol";

contract MockDexLiquidityAdapter is IDexLiquidityAdapter {
    using SafeERC20 for IERC20;

    address public immutable lpToken;

    uint256 public liquidityCounter;

    uint256 public lastTokenAmount;
    uint256 public lastPaymentAmount;

    address public lastToken;
    address public lastPaymentToken;

    event MockLiquidityAdded(
        address indexed token,
        address indexed paymentToken,
        uint256 tokenAmount,
        uint256 paymentAmount,
        uint256 liquidityReceived
    );

    error InvalidLiquidity();

    constructor() {
        MockLPToken lpTokenContract = new MockLPToken();

        lpToken = address(lpTokenContract);
    }

    function addLiquidity(
        address token,
        address paymentToken,
        uint256 tokenAmount,
        uint256 paymentAmount
    )
        external
        returns (
            uint256 tokenUsed,
            uint256 paymentUsed,
            uint256 liquidityReceived
        )
    {
        if (tokenAmount == 0 || paymentAmount == 0) {
            return (0, 0, 0);
        }

        IERC20(token).safeTransferFrom(
            msg.sender,
            address(this),
            tokenAmount
        );

        IERC20(paymentToken).safeTransferFrom(
            msg.sender,
            address(this),
            paymentAmount
        );

        liquidityReceived = _calculateLiquidity(
            tokenAmount,
            paymentAmount
        );

        if (liquidityReceived == 0) {
            revert InvalidLiquidity();
        }

        MockLPToken(lpToken).mint(
            msg.sender,
            liquidityReceived
        );

        liquidityCounter += liquidityReceived;

        lastToken = token;
        lastPaymentToken = paymentToken;

        lastTokenAmount = tokenAmount;
        lastPaymentAmount = paymentAmount;

        emit MockLiquidityAdded(
            token,
            paymentToken,
            tokenAmount,
            paymentAmount,
            liquidityReceived
        );

        return (
            tokenAmount,
            paymentAmount,
            liquidityReceived
        );
    }

    function _calculateLiquidity(
        uint256 tokenAmount,
        uint256 paymentAmount
    )
        internal
        pure
        returns (uint256)
    {
        return _sqrt(tokenAmount * paymentAmount);
    }

    function _sqrt(uint256 x)
        internal
        pure
        returns (uint256)
    {
        if (x == 0) {
            return 0;
        }

        uint256 z = (x + 1) / 2;
        uint256 y = x;

        while (z < y) {
            y = z;
            z = (x / z + z) / 2;
        }

        return y;
    }

    function tokenBalance(address token)
        external
        view
        returns (uint256)
    {
        return IERC20(token).balanceOf(address(this));
    }

    function lpTokenBalance()
        external
        view
        returns (uint256)
    {
        return IERC20(lpToken).balanceOf(address(this));
    }
}