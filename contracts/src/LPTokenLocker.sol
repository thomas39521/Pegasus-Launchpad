
 // SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract LPTokenLocker is ReentrancyGuard {
    using SafeERC20 for IERC20;

    // ------------------------------------------------------------
    // STRUCTS
    // ------------------------------------------------------------

    struct Lock {
        address lpToken;
        address beneficiary;

        uint256 amount;
        uint256 unlockTime;

        bool withdrawn;
    }

    // ------------------------------------------------------------
    // STORAGE
    // ------------------------------------------------------------

    uint256 public nextLockId = 1;

    mapping(uint256 => Lock) public locks;

    mapping(address => uint256) public totalLockedByToken;

    // ------------------------------------------------------------
    // EVENTS
    // ------------------------------------------------------------

    event LiquidityLocked(
        uint256 indexed lockId,
        address indexed lpToken,
        address indexed beneficiary,
        uint256 amount,
        uint256 unlockTime
    );

    event LiquidityUnlocked(
        uint256 indexed lockId,
        address indexed lpToken,
        address indexed beneficiary,
        uint256 amount
    );

    // ------------------------------------------------------------
    // ERRORS
    // ------------------------------------------------------------

    error ZeroAddress();
    error ZeroAmount();
    error InvalidUnlockTime();
    error LockNotFound();
    error NotBeneficiary();
    error LockStillActive();
    error AlreadyWithdrawn();
    error BalanceMismatch();

    // ------------------------------------------------------------
    // CREATE LOCK
    // ------------------------------------------------------------

    function lock(
        address lpToken,
        uint256 amount,
        address beneficiary,
        uint256 unlockTime
    )
        external
        nonReentrant
        returns (uint256 lockId)
    {
        if (
            lpToken == address(0) ||
            beneficiary == address(0)
        ) {
            revert ZeroAddress();
        }

        if (amount == 0) {
            revert ZeroAmount();
        }

        if (unlockTime <= block.timestamp) {
            revert InvalidUnlockTime();
        }

        IERC20 token = IERC20(lpToken);

        uint256 balanceBefore = token.balanceOf(address(this));

        // Pull LP tokens from the caller.
        token.safeTransferFrom(
            msg.sender,
            address(this),
            amount
        );

        uint256 balanceAfter = token.balanceOf(address(this));

        // Verify that the exact requested amount was received.
        if (
            balanceAfter < balanceBefore ||
            balanceAfter - balanceBefore != amount
        ) {
            revert BalanceMismatch();
        }

        lockId = nextLockId++;

        locks[lockId] = Lock({
            lpToken: lpToken,
            beneficiary: beneficiary,
            amount: amount,
            unlockTime: unlockTime,
            withdrawn: false
        });

        totalLockedByToken[lpToken] += amount;

        emit LiquidityLocked(
            lockId,
            lpToken,
            beneficiary,
            amount,
            unlockTime
        );
    }

    // ------------------------------------------------------------
    // WITHDRAW LOCKED LP TOKENS
    // ------------------------------------------------------------

    function unlock(
        uint256 lockId
    ) external nonReentrant {
        Lock storage userLock = locks[lockId];

        if (userLock.lpToken == address(0)) {
            revert LockNotFound();
        }

        if (msg.sender != userLock.beneficiary) {
            revert NotBeneficiary();
        }

        if (userLock.withdrawn) {
            revert AlreadyWithdrawn();
        }

        if (block.timestamp < userLock.unlockTime) {
            revert LockStillActive();
        }

        // Update state before transferring tokens.
        userLock.withdrawn = true;

        totalLockedByToken[userLock.lpToken] -= userLock.amount;

        IERC20(userLock.lpToken).safeTransfer(
            userLock.beneficiary,
            userLock.amount
        );

        emit LiquidityUnlocked(
            lockId,
            userLock.lpToken,
            userLock.beneficiary,
            userLock.amount
        );
    }

    // ------------------------------------------------------------
    // VIEW FUNCTIONS
    // ------------------------------------------------------------

    function getLock(
        uint256 lockId
    ) external view returns (Lock memory) {
        Lock memory userLock = locks[lockId];

        if (userLock.lpToken == address(0)) {
            revert LockNotFound();
        }

        return userLock;
    }

    function isUnlocked(
        uint256 lockId
    ) external view returns (bool) {
        Lock memory userLock = locks[lockId];

        if (userLock.lpToken == address(0)) {
            revert LockNotFound();
        }

        return (
            !userLock.withdrawn &&
            block.timestamp >= userLock.unlockTime
        );
    }

    function remainingLockTime(
        uint256 lockId
    ) external view returns (uint256) {
        Lock memory userLock = locks[lockId];

        if (userLock.lpToken == address(0)) {
            revert LockNotFound();
        }

        if (
            userLock.withdrawn ||
            block.timestamp >= userLock.unlockTime
        ) {
            return 0;
        }

        return userLock.unlockTime - block.timestamp;
    }
}
