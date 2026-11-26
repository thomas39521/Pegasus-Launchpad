// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {AllocationManager} from "../src/AllocationManager.sol";

contract AllocationManagerTest is Test {

    AllocationManager manager;

    address alice;
    address bob;
    address charlie;
    address david;
    address sale;

    uint256 constant POOL = 20_000_000 ether;

    function setUp() public {
        manager = new AllocationManager(POOL);

        alice = makeAddr("alice");
        bob = makeAddr("bob");
        charlie = makeAddr("charlie");
        david = makeAddr("david");
        sale = makeAddr("sale");

        // The test contract is the owner,
        // so it can configure the sale address.
        manager.setSale(sale);
    }

    function testConfiguration()
        public
        view
    {
        assertEq(
            manager.owner(),
            address(this)
        );

        assertEq(
            manager.sale(),
            sale
        );

        assertEq(
            manager.allocationPool(),
            POOL
        );

        assertEq(
            manager.totalRequested(),
            0
        );

        assertFalse(
            manager.finalized()
        );
    }

    function testRecordRequest()
        public
    {
        vm.prank(sale);

        manager.recordRequest(
            alice,
            5_000_000 ether
        );

        assertEq(
            manager.requested(alice),
            5_000_000 ether
        );

        assertEq(
            manager.totalRequested(),
            5_000_000 ether
        );

        assertEq(
            manager.getParticipantCount(),
            1
        );

        assertEq(
            manager.getParticipant(0),
            alice
        );
    }

    function testOnlySaleCanRecordRequest()
        public
    {
        vm.prank(alice);

        vm.expectRevert(
            AllocationManager.NotSale.selector
        );

        manager.recordRequest(
            alice,
            5_000_000 ether
        );
    }

    function testMultipleRequests()
        public
    {
        vm.startPrank(sale);

        manager.recordRequest(
            alice,
            5_000_000 ether
        );

        manager.recordRequest(
            bob,
            8_000_000 ether
        );

        manager.recordRequest(
            charlie,
            12_000_000 ether
        );

        vm.stopPrank();

        assertEq(
            manager.totalRequested(),
            25_000_000 ether
        );

        assertEq(
            manager.getParticipantCount(),
            3
        );
    }

    function testUserCanIncreaseRequest()
        public
    {
        vm.startPrank(sale);

        manager.recordRequest(
            alice,
            5_000_000 ether
        );

        manager.recordRequest(
            alice,
            8_000_000 ether
        );

        vm.stopPrank();

        assertEq(
            manager.requested(alice),
            8_000_000 ether
        );

        assertEq(
            manager.totalRequested(),
            8_000_000 ether
        );

        assertEq(
            manager.getParticipantCount(),
            1
        );
    }

    function testUserCanDecreaseRequest()
        public
    {
        vm.startPrank(sale);

        manager.recordRequest(
            alice,
            8_000_000 ether
        );

        manager.recordRequest(
            alice,
            5_000_000 ether
        );

        vm.stopPrank();

        assertEq(
            manager.requested(alice),
            5_000_000 ether
        );

        assertEq(
            manager.totalRequested(),
            5_000_000 ether
        );
    }

    function testCannotRecordZeroRequest()
        public
    {
        vm.prank(sale);

        vm.expectRevert(
            AllocationManager.ZeroAmount.selector
        );

        manager.recordRequest(
            alice,
            0
        );
    }

    function testCannotRecordForZeroAddress()
        public
    {
        vm.prank(sale);

        vm.expectRevert(
            AllocationManager.ZeroAddress.selector
        );

        manager.recordRequest(
            address(0),
            5_000_000 ether
        );
    }

    function testCannotFinalizeWithoutRequests()
        public
    {
        vm.expectRevert(
            AllocationManager.NoRequests.selector
        );

        manager.finalize();
    }

    function testProRataAllocation()
        public
    {
        vm.startPrank(sale);

        manager.recordRequest(
            alice,
            5_000_000 ether
        );

        manager.recordRequest(
            bob,
            8_000_000 ether
        );

        manager.recordRequest(
            charlie,
            12_000_000 ether
        );

        manager.recordRequest(
            david,
            5_000_000 ether
        );

        vm.stopPrank();

        assertEq(
            manager.totalRequested(),
            30_000_000 ether
        );

        manager.finalize();

        uint256 aliceExpected =
            5_000_000 ether
            * POOL
            / 30_000_000 ether;

        uint256 bobExpected =
            8_000_000 ether
            * POOL
            / 30_000_000 ether;

        uint256 charlieExpected =
            12_000_000 ether
            * POOL
            / 30_000_000 ether;

        uint256 davidExpected =
            5_000_000 ether
            * POOL
            / 30_000_000 ether;

        assertEq(
            manager.allocation(alice),
            aliceExpected
        );

        assertEq(
            manager.allocation(bob),
            bobExpected
        );

        assertEq(
            manager.allocation(charlie),
            charlieExpected
        );

        assertEq(
            manager.allocation(david),
            davidExpected
        );

        assertTrue(
            manager.finalized()
        );
    }

    function testNoOversubscription()
        public
    {
        vm.startPrank(sale);

        manager.recordRequest(
            alice,
            5_000_000 ether
        );

        manager.recordRequest(
            bob,
            5_000_000 ether
        );

        vm.stopPrank();

        manager.finalize();

        assertEq(
            manager.allocation(alice),
            5_000_000 ether
        );

        assertEq(
            manager.allocation(bob),
            5_000_000 ether
        );
    }

    function testCannotRecordAfterFinalization()
        public
    {
        vm.prank(sale);

        manager.recordRequest(
            alice,
            5_000_000 ether
        );

        manager.finalize();

        vm.prank(sale);

        vm.expectRevert(
            AllocationManager.AlreadyFinalized.selector
        );

        manager.recordRequest(
            bob,
            5_000_000 ether
        );
    }

    function testCannotFinalizeTwice()
        public
    {
        vm.prank(sale);

        manager.recordRequest(
            alice,
            5_000_000 ether
        );

        manager.finalize();

        vm.expectRevert(
            AllocationManager.AlreadyFinalized.selector
        );

        manager.finalize();
    }

    function testOnlyOwnerCanFinalize()
        public
    {
        vm.prank(sale);

        manager.recordRequest(
            alice,
            5_000_000 ether
        );

        vm.prank(bob);

        vm.expectRevert(
            AllocationManager.NotOwner.selector
        );

        manager.finalize();
    }

    function testRemainingUnallocated()
        public
    {
        AllocationManager smallManager =
            new AllocationManager(100);

        address smallSale =
            makeAddr("smallSale");

        smallManager.setSale(
            smallSale
        );

        vm.startPrank(smallSale);

        smallManager.recordRequest(
            alice,
            101
        );

        smallManager.recordRequest(
            bob,
            101
        );

        smallManager.recordRequest(
            charlie,
            101
        );

        vm.stopPrank();

        smallManager.finalize();

        assertEq(
            smallManager.allocation(alice),
            33
        );

        assertEq(
            smallManager.allocation(bob),
            33
        );

        assertEq(
            smallManager.allocation(charlie),
            33
        );

        assertEq(
            smallManager.getRemainingUnallocated(),
            1
        );
    }
}