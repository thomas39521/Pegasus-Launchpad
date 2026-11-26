// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {
    IERC20
} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {
    SafeERC20
} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {
    ReentrancyGuard
} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract LiquidityLocker
    is ReentrancyGuard
{
    using SafeERC20 for IERC20;

    IERC20 public immutable lpToken;

    address public immutable owner;

    address public immutable beneficiary;

    uint256 public immutable unlockTimestamp;

    uint256 public immutable lockedAmount;

    bool public withdrawn;

    event LiquidityLocked(
        address indexed lpToken,
        address indexed beneficiary,
        uint256 amount,
        uint256 unlockTimestamp
    );

    event LiquidityWithdrawn(
        address indexed beneficiary,
        uint256 amount
    );

    error ZeroAddress();

    error InvalidAmount();

    error InvalidUnlockTimestamp();

    error NotOwner();

    error AlreadyWithdrawn();

    error StillLocked();

    error NothingToWithdraw();

    constructor(
        address lpToken_,
        address beneficiary_,
        uint256 amount_,
        uint256 unlockTimestamp_
    )
    {
        if (
            lpToken_ == address(0) ||
            beneficiary_ == address(0)
        ) {
            revert ZeroAddress();
        }

        if (amount_ == 0) {
            revert InvalidAmount();
        }

        if (
            unlockTimestamp_
            <= block.timestamp
        ) {
            revert InvalidUnlockTimestamp();
        }

        lpToken =
            IERC20(lpToken_);

        owner =
            msg.sender;

        beneficiary =
            beneficiary_;

        unlockTimestamp =
            unlockTimestamp_;

        lockedAmount =
            amount_;
    }

    modifier onlyOwner()
    {
        if (msg.sender != owner) {
            revert NotOwner();
        }

        _;
    }

    /*
     * The owner must transfer the LP tokens
     * into this contract.
     *
     * We intentionally keep this separate from
     * the constructor because the locker does not
     * need to know how the LP tokens were created.
     */
    function lock()
        external
        onlyOwner
        nonReentrant
    {
        uint256 balance =
            lpToken.balanceOf(
                address(this)
            );

        if (
            balance < lockedAmount
        ) {
            revert NothingToWithdraw();
        }

        emit LiquidityLocked(
            address(lpToken),
            beneficiary,
            lockedAmount,
            unlockTimestamp
        );
    }

    function withdraw()
        external
        nonReentrant
    {
        if (
            msg.sender != beneficiary
        ) {
            revert NotOwner();
        }

        if (withdrawn) {
            revert AlreadyWithdrawn();
        }

        if (
            block.timestamp
            < unlockTimestamp
        ) {
            revert StillLocked();
        }

        uint256 balance =
            lpToken.balanceOf(
                address(this)
            );

        if (balance == 0) {
            revert NothingToWithdraw();
        }

        withdrawn = true;

        lpToken.safeTransfer(
            beneficiary,
            balance
        );

        emit LiquidityWithdrawn(
            beneficiary,
            balance
        );
    }

    function remainingLockedAmount()
        external
        view
        returns (uint256)
    {
        if (withdrawn) {
            return 0;
        }

        return
            lpToken.balanceOf(
                address(this)
            );
    }

    function isUnlocked()
        external
        view
        returns (bool)
    {
        return
            block.timestamp
            >= unlockTimestamp;
    }

    function lpTokenBalance()
        external
        view
        returns (uint256)
    {
        return
            lpToken.balanceOf(
                address(this)
            );
    }
}