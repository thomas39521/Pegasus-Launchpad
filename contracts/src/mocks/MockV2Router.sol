// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {MockV2Factory} from "./MockV2Factory.sol";
import {MockV2Pair} from "./MockV2Pair.sol";

/// @notice Minimal addLiquidity-only router for local tests; not production code.
contract MockV2Router {
    using SafeERC20 for IERC20;

    address public immutable factory;
    address public immutable WETH;

    error Expired();
    error PairMissing();
    error InsufficientAmount();
    error Slippage();

    constructor(address factory_, address weth_) {
        factory = factory_;
        WETH = weth_;
    }

    function addLiquidity(
        address tokenA,
        address tokenB,
        uint256 amountADesired,
        uint256 amountBDesired,
        uint256 amountAMin,
        uint256 amountBMin,
        address to,
        uint256 deadline
    ) external returns (uint256 amountA, uint256 amountB, uint256 liquidity) {
        if (block.timestamp > deadline) revert Expired();
        address pairAddress = MockV2Factory(factory).getPair(tokenA, tokenB);
        if (pairAddress == address(0)) revert PairMissing();

        (uint256 reserveA, uint256 reserveB) = _reservesFor(
            pairAddress, tokenA, tokenB
        );

        if (reserveA == 0 && reserveB == 0) {
            (amountA, amountB) = (amountADesired, amountBDesired);
        } else {
            uint256 amountBOptimal = Math.mulDiv(
                amountADesired, reserveB, reserveA
            );
            if (amountBOptimal <= amountBDesired) {
                (amountA, amountB) = (amountADesired, amountBOptimal);
            } else {
                uint256 amountAOptimal = Math.mulDiv(
                    amountBDesired, reserveA, reserveB
                );
                (amountA, amountB) = (amountAOptimal, amountBDesired);
            }
        }

        if (amountA < amountAMin || amountB < amountBMin) revert Slippage();
        if (amountA == 0 || amountB == 0) revert InsufficientAmount();

        IERC20(tokenA).safeTransferFrom(msg.sender, pairAddress, amountA);
        IERC20(tokenB).safeTransferFrom(msg.sender, pairAddress, amountB);
        liquidity = MockV2Pair(pairAddress).mint(to);
    }

    function _reservesFor(address pairAddress, address tokenA, address tokenB)
        private view returns (uint256 reserveA, uint256 reserveB)
    {
        MockV2Pair pair = MockV2Pair(pairAddress);
        (uint112 reserve0, uint112 reserve1,) = pair.getReserves();
        if (pair.token0() == tokenA && pair.token1() == tokenB) {
            return (reserve0, reserve1);
        }
        return (reserve1, reserve0);
    }
}
