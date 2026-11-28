// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {
    Test
} from "forge-std/Test.sol";

import {
    IERC20
} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {
    LiquidityLocker
} from "../src/LiquidityLocker.sol";

import {
    MockUSDC
} from "../src/mocks/MockUSDC.sol";


contract LiquidityLockerTest is Test {
    MockUSDC public lpToken;

    LiquidityLocker public locker;

    address public owner;

    address public beneficiary;

    uint256 public constant LOCKED_AMOUNT =
        100_000 ether;

    uint256 public unlockTimestamp;

    function setUp()
        public
    {
        owner =
            makeAddr("owner");

        beneficiary =
            makeAddr("beneficiary");

        vm.startPrank(owner);

        lpToken =
            new MockUSDC();

        unlockTimestamp =
            block.timestamp
            + 30 days;

        locker =
            new LiquidityLocker(
                address(lpToken),
                beneficiary,
                LOCKED_AMOUNT,
                unlockTimestamp
            );

        lpToken.mint(
            address(locker),
            LOCKED_AMOUNT
        );

        vm.stopPrank();
    }

    function testInitialState()
        public
    {
        assertEq(
            address(locker.lpToken()),
            address(lpToken)
        );

        assertEq(
            locker.owner(),
            owner
        );

        assertEq(
            locker.beneficiary(),
            beneficiary
        );

        assertEq(
            locker.unlockTimestamp(),
            unlockTimestamp
        );

        assertEq(
            locker.lockedAmount(),
            LOCKED_AMOUNT
        );

        assertFalse(
            locker.withdrawn()
        );

        assertEq(
            locker.lpTokenBalance(),
            LOCKED_AMOUNT
        );
    }

    function testCannotWithdrawBeforeUnlock()
        public
    {
        vm.prank(beneficiary);

        vm.expectRevert(
            LiquidityLocker.StillLocked.selector
        );

        locker.withdraw();
    }

    function testCannotWithdrawAsWrongUser()
        public
    {
        address attacker =
            makeAddr("attacker");

        vm.prank(attacker);

        vm.expectRevert(
            LiquidityLocker.NotOwner.selector
        );

        locker.withdraw();
    }

    function testWithdrawAfterUnlock()
        public
    {
        vm.warp(
            unlockTimestamp
        );

        uint256 balanceBefore =
            lpToken.balanceOf(
                beneficiary
            );

        vm.prank(beneficiary);

        locker.withdraw();

        uint256 balanceAfter =
            lpToken.balanceOf(
                beneficiary
            );

        assertEq(
            balanceAfter - balanceBefore,
            LOCKED_AMOUNT
        );

        assertTrue(
            locker.withdrawn()
        );

        assertEq(
            locker.lpTokenBalance(),
            0
        );
    }

    function testCannotWithdrawTwice()
        public
    {
        vm.warp(
            unlockTimestamp
        );

        vm.prank(beneficiary);

        locker.withdraw();

        vm.prank(beneficiary);

        vm.expectRevert(
            LiquidityLocker.AlreadyWithdrawn.selector
        );

        locker.withdraw();
    }

    function testRemainingLockedAmount()
        public
    {
        assertEq(
            locker.remainingLockedAmount(),
            LOCKED_AMOUNT
        );

        vm.warp(
            unlockTimestamp
        );

        vm.prank(beneficiary);

        locker.withdraw();

        assertEq(
            locker.remainingLockedAmount(),
            0
        );
    }

    function testIsUnlocked()
        public
    {
        assertFalse(
            locker.isUnlocked()
        );

        vm.warp(
            unlockTimestamp
        );

        assertTrue(
            locker.isUnlocked()
        );
    }
}