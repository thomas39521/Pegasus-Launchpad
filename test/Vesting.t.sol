
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {Vesting} from "../src/Vesting.sol";
import {LaunchToken} from "../src/LaunchToken.sol";

contract VestingTest is Test {
    Vesting public vesting;
    LaunchToken public token;

    address public owner = address(0x1001);
    address public alice = address(0x2001);
    address public bob = address(0x2002);
    address public treasury = address(0x3001);
    address public attacker = address(0x9999);

    uint256 public constant TOTAL_SUPPLY = 1_000_000 ether;
    uint256 public constant FUND_AMOUNT = 100_000 ether;
    uint256 public constant VESTING_AMOUNT = 10_000 ether;

    uint256 public constant START_TIME = 1_800_000_000;
    uint256 public constant CLIFF_DURATION = 20 days;
    uint256 public constant VESTING_DURATION = 100 days;
    uint256 public constant TGE_UNLOCK_BPS = 2_000;

    function setUp() public {
        vm.warp(START_TIME);

        vm.prank(owner);
        token = new LaunchToken(
            "Vesting Token",
            "VEST",
            TOTAL_SUPPLY,
            owner,
            treasury,
            treasury,
            owner,
            0,
            0,
            4000,
            3000,
            2000,
            1000
        );

        // The owner must deploy Vesting.
        vm.prank(owner);
        vesting = new Vesting(address(token));

        vm.startPrank(owner);

        token.approve(address(vesting), FUND_AMOUNT);
        vesting.fund(FUND_AMOUNT);

        vm.stopPrank();
    }

    function _createAliceSchedule(bool revocable)
        internal
        returns (uint256 scheduleId)
    {
        vm.prank(owner);

        scheduleId = vesting.createVestingSchedule(
            alice,
            VESTING_AMOUNT,
            START_TIME,
            CLIFF_DURATION,
            VESTING_DURATION,
            TGE_UNLOCK_BPS,
            revocable
        );
    }

    function testInitialFunding() public view {
        assertEq(vesting.totalFunded(), FUND_AMOUNT);
        assertEq(vesting.totalAllocated(), 0);
        assertEq(token.balanceOf(address(vesting)), FUND_AMOUNT);
        assertEq(vesting.owner(), owner);
    }

    function testCreateVestingSchedule() public {
        uint256 scheduleId = _createAliceSchedule(true);

        assertEq(scheduleId, 0);
        assertEq(vesting.totalAllocated(), VESTING_AMOUNT);
        assertEq(vesting.scheduleCount(), 1);
    }

    function testOnlyOwnerCanCreateSchedule() public {
        vm.prank(attacker);
        vm.expectRevert();

        vesting.createVestingSchedule(
            alice,
            VESTING_AMOUNT,
            START_TIME,
            CLIFF_DURATION,
            VESTING_DURATION,
            TGE_UNLOCK_BPS,
            true
        );
    }

    function testTGEUnlock() public {
        uint256 scheduleId = _createAliceSchedule(false);

        uint256 expectedTGE =
            VESTING_AMOUNT * TGE_UNLOCK_BPS / 10_000;

        vm.warp(START_TIME + 1);

        vm.prank(alice);
        vesting.claim(scheduleId);

        assertEq(token.balanceOf(alice), expectedTGE);
    }

    function testCannotClaimBeforeTGE() public {
        uint256 scheduleId = _createAliceSchedule(false);

        vm.warp(START_TIME - 1);

        vm.prank(alice);
        vm.expectRevert();

        vesting.claim(scheduleId);
    }

    function testCannotClaimBeforeCliffBeyondTGE() public {
        uint256 scheduleId = _createAliceSchedule(false);

        vm.warp(START_TIME + 10 days);

        uint256 expectedTGE =
            VESTING_AMOUNT * TGE_UNLOCK_BPS / 10_000;

        vm.prank(alice);
        vesting.claim(scheduleId);

        assertEq(token.balanceOf(alice), expectedTGE);
    }

    function testLinearVestingAfterCliff() public {
        uint256 scheduleId = _createAliceSchedule(false);

        // 60 days after start:
        // 20 days cliff + 40 days linear vesting.
        vm.warp(START_TIME + 60 days);

        uint256 tgeAmount =
            VESTING_AMOUNT * TGE_UNLOCK_BPS / 10_000;

        uint256 linearAmount =
            (VESTING_AMOUNT - tgeAmount) *
            40 days /
            (VESTING_DURATION - CLIFF_DURATION);

        uint256 expectedAmount = tgeAmount + linearAmount;

        vm.prank(alice);
        vesting.claim(scheduleId);

        assertEq(token.balanceOf(alice), expectedAmount);
    }

    function testFullyVestedAtEnd() public {
        uint256 scheduleId = _createAliceSchedule(false);

        vm.warp(START_TIME + VESTING_DURATION);

        vm.prank(alice);
        vesting.claim(scheduleId);

        assertEq(token.balanceOf(alice), VESTING_AMOUNT);
    }

    function testCannotClaimMoreThanOnce() public {
        uint256 scheduleId = _createAliceSchedule(false);

        vm.warp(START_TIME + VESTING_DURATION);

        vm.prank(alice);
        vesting.claim(scheduleId);

        vm.prank(alice);
        vm.expectRevert();

        vesting.claim(scheduleId);
    }

    function testCannotClaimAnotherUsersSchedule() public {
        uint256 scheduleId = _createAliceSchedule(false);

        vm.warp(START_TIME + VESTING_DURATION);

        vm.prank(bob);
        vm.expectRevert();

        vesting.claim(scheduleId);
    }

    function testRevokeSchedule() public {
        uint256 scheduleId = _createAliceSchedule(true);

        vm.warp(START_TIME + 60 days);

        vm.prank(owner);
        vesting.revoke(scheduleId);

        // At day 60, 60% of the allocation is vested.
        assertEq(vesting.totalAllocated(), 6_000 ether);
    }

    function testRevocationPreservesEarnedTokens() public {
        uint256 scheduleId = _createAliceSchedule(true);

        vm.warp(START_TIME + 60 days);

        uint256 tgeAmount =
            VESTING_AMOUNT * TGE_UNLOCK_BPS / 10_000;

        uint256 linearAmount =
            (VESTING_AMOUNT - tgeAmount) *
            40 days /
            (VESTING_DURATION - CLIFF_DURATION);

        uint256 earnedAmount = tgeAmount + linearAmount;

        vm.prank(owner);
        vesting.revoke(scheduleId);

        vm.prank(alice);
        vesting.claim(scheduleId);

        assertEq(token.balanceOf(alice), earnedAmount);
    }

    function testCannotRevokeNonRevocableSchedule() public {
        uint256 scheduleId = _createAliceSchedule(false);

        vm.prank(owner);
        vm.expectRevert();

        vesting.revoke(scheduleId);
    }

    function testCannotRevokeTwice() public {
        uint256 scheduleId = _createAliceSchedule(true);

        vm.prank(owner);
        vesting.revoke(scheduleId);

        vm.prank(owner);
        vm.expectRevert();

        vesting.revoke(scheduleId);
    }

    function testWithdrawUnallocatedTokens() public {
        _createAliceSchedule(false);

        uint256 unallocated = FUND_AMOUNT - VESTING_AMOUNT;

        vm.prank(owner);
        vesting.withdrawUnallocatedTokens(treasury);

        assertEq(token.balanceOf(treasury), unallocated);
    }

    function testCannotWithdrawAllocatedTokens() public {
        _createAliceSchedule(false);

        vm.prank(owner);
        vesting.withdrawUnallocatedTokens(treasury);

        assertEq(
            token.balanceOf(address(vesting)),
            VESTING_AMOUNT
        );
    }
}
