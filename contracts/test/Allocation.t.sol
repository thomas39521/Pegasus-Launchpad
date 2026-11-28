
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {Allocation} from "../src/Allocation.sol";
import {LaunchToken} from "../src/LaunchToken.sol";

contract AllocationTest is Test {
    Allocation public allocation;
    LaunchToken public token;

    address public owner = address(0x1001);
    address public alice = address(0x2001);
    address public bob = address(0x2002);
    address public attacker = address(0x9999);
    address public treasury = address(0x3001);

    uint256 public constant TOKEN_SUPPLY = 1_000_000 ether;
    uint256 public constant FUND_AMOUNT = 100_000 ether;

    function setUp() public {
        // Deploy token as owner.
        vm.prank(owner);

        token = new LaunchToken(
            "Allocation Token",
            "ALLOC",
            TOKEN_SUPPLY,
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

        // Deploy Allocation as owner.
        vm.prank(owner);

        allocation = new Allocation(address(token));

        // Fund Allocation as owner.
        vm.startPrank(owner);

        token.approve(
            address(allocation),
            FUND_AMOUNT
        );

        allocation.fund(FUND_AMOUNT);

        vm.stopPrank();
    }

    function testInitialFunding() public view {
        assertEq(
            allocation.totalAllocated(),
            0
        );

        assertEq(
            allocation.availableInventory(),
            FUND_AMOUNT
        );

        assertEq(
            token.balanceOf(address(allocation)),
            FUND_AMOUNT
        );
    }

    function testCreateAllocation() public {
        uint256 amount = 1_000 ether;

        vm.prank(owner);

        allocation.createAllocation(
            alice,
            amount
        );

        (
            uint256 totalAmount,
            uint256 claimedAmount,
            bool exists
        ) = allocation.allocations(alice);

        assertEq(totalAmount, amount);
        assertEq(claimedAmount, 0);
        assertTrue(exists);

        assertEq(
            allocation.totalAllocated(),
            amount
        );

        assertEq(
            allocation.availableInventory(),
            FUND_AMOUNT - amount
        );
    }

    function testCannotCreateDuplicateAllocation() public {
        vm.startPrank(owner);

        allocation.createAllocation(
            alice,
            1_000 ether
        );

        vm.expectRevert(
            Allocation.AllocationAlreadyExists.selector
        );

        allocation.createAllocation(
            alice,
            2_000 ether
        );

        vm.stopPrank();
    }

    function testCannotAllocateMoreThanInventory() public {
        vm.prank(owner);

        vm.expectRevert(
            Allocation.InsufficientInventory.selector
        );

        allocation.createAllocation(
            alice,
            FUND_AMOUNT + 1
        );
    }

    function testOnlyOwnerCanCreateAllocation() public {
        vm.prank(attacker);

        vm.expectRevert(
            Allocation.NotOwner.selector
        );

        allocation.createAllocation(
            alice,
            1_000 ether
        );
    }

    function testUpdateAllocation() public {
        vm.startPrank(owner);

        allocation.createAllocation(
            alice,
            1_000 ether
        );

        allocation.updateAllocation(
            alice,
            2_000 ether
        );

        vm.stopPrank();

        (
            uint256 totalAmount,
            uint256 claimedAmount,
            bool exists
        ) = allocation.allocations(alice);

        assertEq(totalAmount, 2_000 ether);
        assertEq(claimedAmount, 0);
        assertTrue(exists);

        assertEq(
            allocation.totalAllocated(),
            2_000 ether
        );
    }

    function testFinalizeAllocations() public {
        vm.prank(owner);

        allocation.createAllocation(
            alice,
            1_000 ether
        );

        vm.prank(owner);

        allocation.finalizeAllocations();

        assertTrue(
            allocation.allocationsFinalized()
        );
    }

    function testCannotCreateAllocationAfterFinalization()
        public
    {
        vm.prank(owner);
        allocation.finalizeAllocations();

        vm.prank(owner);

        vm.expectRevert(
            Allocation.AllocationAlreadyFinalized.selector
        );

        allocation.createAllocation(
            alice,
            1_000 ether
        );
    }

    function testCannotClaimBeforeFinalization() public {
        vm.prank(owner);

        allocation.createAllocation(
            alice,
            1_000 ether
        );

        vm.prank(alice);

        vm.expectRevert(
            Allocation.AllocationNotFinalized.selector
        );

        allocation.claim();
    }

    function testClaimAllocation() public {
        uint256 amount = 1_000 ether;

        vm.startPrank(owner);

        allocation.createAllocation(
            alice,
            amount
        );

        allocation.finalizeAllocations();

        vm.stopPrank();

        vm.prank(alice);

        allocation.claim();

        assertEq(
            token.balanceOf(alice),
            amount
        );

        assertEq(
            allocation.totalClaimed(),
            amount
        );
    }

    function testCannotClaimTwice() public {
        vm.startPrank(owner);

        allocation.createAllocation(
            alice,
            1_000 ether
        );

        allocation.finalizeAllocations();

        vm.stopPrank();

        vm.prank(alice);
        allocation.claim();

        vm.prank(alice);

        vm.expectRevert(
            Allocation.NothingToClaim.selector
        );

        allocation.claim();
    }

    function testCannotClaimAnotherUsersAllocation() public {
        vm.startPrank(owner);

        allocation.createAllocation(
            alice,
            1_000 ether
        );

        allocation.finalizeAllocations();

        vm.stopPrank();

        vm.prank(bob);

        vm.expectRevert(
            Allocation.AllocationDoesNotExist.selector
        );

        allocation.claim();
    }

    function testWithdrawUnallocatedTokens() public {
        uint256 allocatedAmount = 1_000 ether;

        vm.startPrank(owner);

        allocation.createAllocation(
            alice,
            allocatedAmount
        );

        allocation.finalizeAllocations();

        allocation.withdrawUnallocatedTokens(
            treasury
        );

        vm.stopPrank();

        assertEq(
            token.balanceOf(treasury),
            FUND_AMOUNT - allocatedAmount
        );

        assertEq(
            allocation.availableInventory(),
            0
        );
    }

    function testCannotWithdrawUnallocatedBeforeFinalization()
        public
    {
        vm.prank(owner);

        vm.expectRevert(
            Allocation.AllocationNotFinalized.selector
        );

        allocation.withdrawUnallocatedTokens(
            treasury
        );
    }
}
