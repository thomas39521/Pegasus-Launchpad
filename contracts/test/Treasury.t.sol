
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {Treasury} from "../src/Treasury.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";

contract TreasuryTest is Test {
    Treasury public treasury;
    MockUSDC public usdc;

    address public owner = address(0x1001);
    address public operator = address(0x2001);
    address public alice = address(0x3001);
    address public bob = address(0x3002);
    address public attacker = address(0x9999);

    uint256 public constant INITIAL_LIMIT = 10_000 * 1e6;
    uint256 public constant DEPOSIT_AMOUNT = 50_000 * 1e6;

    function setUp() public {
        usdc = new MockUSDC();

        vm.prank(owner);

        treasury = new Treasury(
            address(usdc),
            INITIAL_LIMIT
        );

        usdc.mint(alice, 100_000 * 1e6);

        vm.prank(alice);
        usdc.approve(
            address(treasury),
            type(uint256).max
        );

        vm.prank(owner);
        treasury.setApprovedRecipient(bob, true);
    }

    function testInitialConfiguration() public view {
        assertEq(
            address(treasury.paymentToken()),
            address(usdc)
        );

        assertEq(
            treasury.owner(),
            owner
        );

        assertEq(
            treasury.maxWithdrawalPerTransaction(),
            INITIAL_LIMIT
        );
    }

    function testDeposit() public {
        vm.prank(alice);

        treasury.deposit(DEPOSIT_AMOUNT);

        assertEq(
            treasury.treasuryBalance(),
            DEPOSIT_AMOUNT
        );

        assertEq(
            treasury.totalDeposited(),
            DEPOSIT_AMOUNT
        );

        assertEq(
            usdc.balanceOf(address(treasury)),
            DEPOSIT_AMOUNT
        );
    }

    function testCannotDepositZero() public {
        vm.prank(alice);

        vm.expectRevert();

        treasury.deposit(0);
    }

    function testOwnerCanWithdraw() public {
        vm.prank(alice);
        treasury.deposit(DEPOSIT_AMOUNT);

        uint256 withdrawalAmount = 5_000 * 1e6;

        vm.prank(owner);

        treasury.withdraw(
            bob,
            withdrawalAmount
        );

        assertEq(
            usdc.balanceOf(bob),
            withdrawalAmount
        );

        assertEq(
            treasury.totalWithdrawn(),
            withdrawalAmount
        );
    }

    function testOperatorCanWithdraw() public {
        vm.prank(alice);
        treasury.deposit(DEPOSIT_AMOUNT);

        vm.startPrank(owner);

        treasury.setOperator(operator, true);

        vm.stopPrank();

        vm.prank(operator);

        treasury.withdraw(
            bob,
            2_000 * 1e6
        );

        assertEq(
            usdc.balanceOf(bob),
            2_000 * 1e6
        );
    }

    function testCannotWithdrawWithoutPermission() public {
        vm.prank(alice);
        treasury.deposit(DEPOSIT_AMOUNT);

        vm.prank(attacker);

        vm.expectRevert();

        treasury.withdraw(
            bob,
            1_000 * 1e6
        );
    }

    function testCannotWithdrawToUnapprovedRecipient() public {
        vm.prank(alice);
        treasury.deposit(DEPOSIT_AMOUNT);

        vm.prank(owner);

        vm.expectRevert();

        treasury.withdraw(
            attacker,
            1_000 * 1e6
        );
    }

    function testCannotExceedWithdrawalLimit() public {
        vm.prank(alice);
        treasury.deposit(DEPOSIT_AMOUNT);

        vm.prank(owner);

        vm.expectRevert();

        treasury.withdraw(
            bob,
            INITIAL_LIMIT + 1
        );
    }

    function testCannotWithdrawMoreThanBalance() public {
        vm.prank(alice);
        treasury.deposit(1_000 * 1e6);

        vm.prank(owner);

        vm.expectRevert();

        treasury.withdraw(
            bob,
            2_000 * 1e6
        );
    }

    function testOwnerCanUpdateWithdrawalLimit() public {
        uint256 newLimit = 20_000 * 1e6;

        vm.prank(owner);

        treasury.setMaxWithdrawalPerTransaction(
            newLimit
        );

        assertEq(
            treasury.maxWithdrawalPerTransaction(),
            newLimit
        );
    }

    function testOnlyOwnerCanUpdateWithdrawalLimit() public {
        vm.prank(attacker);

        vm.expectRevert();

        treasury.setMaxWithdrawalPerTransaction(
            20_000 * 1e6
        );
    }

    function testOwnerCanApproveRecipient() public {
        vm.prank(owner);

        treasury.setApprovedRecipient(
            alice,
            true
        );

        assertTrue(
            treasury.approvedRecipients(alice)
        );
    }

    function testOwnerCanRevokeRecipient() public {
        vm.prank(owner);

        treasury.setApprovedRecipient(
            bob,
            false
        );

        assertFalse(
            treasury.approvedRecipients(bob)
        );
    }

    function testOwnerCanSetOperator() public {
        vm.prank(owner);

        treasury.setOperator(
            operator,
            true
        );

        assertTrue(
            treasury.operators(operator)
        );
    }

    function testOwnerCanRevokeOperator() public {
        vm.prank(owner);

        treasury.setOperator(
            operator,
            true
        );

        vm.prank(owner);

        treasury.setOperator(
            operator,
            false
        );

        assertFalse(
            treasury.operators(operator)
        );
    }

    function testAvailableWithdrawal() public {
        vm.prank(alice);
        treasury.deposit(DEPOSIT_AMOUNT);

        assertEq(
            treasury.availableWithdrawal(),
            INITIAL_LIMIT
        );
    }

    function testWithdrawalAccounting() public {
        vm.prank(alice);
        treasury.deposit(DEPOSIT_AMOUNT);

        vm.startPrank(owner);

        treasury.withdraw(
            bob,
            3_000 * 1e6
        );

        treasury.withdraw(
            bob,
            2_000 * 1e6
        );

        vm.stopPrank();

        assertEq(
            treasury.totalDeposited(),
            DEPOSIT_AMOUNT
        );

        assertEq(
            treasury.totalWithdrawn(),
            5_000 * 1e6
        );

        assertEq(
            treasury.treasuryBalance(),
            DEPOSIT_AMOUNT - 5_000 * 1e6
        );
    }
}
