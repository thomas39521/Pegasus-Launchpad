// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";

contract MockUSDCTest is Test {

    MockUSDC usdc;

    address alice;
    address bob;

    function setUp() public {
        usdc = new MockUSDC();

        alice = makeAddr("alice");
        bob = makeAddr("bob");
    }

    function testTokenMetadata() public {
        assertEq(
            usdc.name(),
            "Mock USD Coin"
        );

        assertEq(
            usdc.symbol(),
            "mUSDC"
        );

        assertEq(
            usdc.decimals(),
            6
        );
    }

    function testInitialSupply() public {
        uint256 expectedSupply =
            1_000_000_000 * 10 ** 6;

        assertEq(
            usdc.totalSupply(),
            expectedSupply
        );

        assertEq(
            usdc.balanceOf(address(this)),
            expectedSupply
        );
    }

    function testTransfer() public {

        uint256 amount =
            100 * 10 ** 6;

        usdc.transfer(
            alice,
            amount
        );

        assertEq(
            usdc.balanceOf(alice),
            amount
        );
    }

    function testApprove() public {

        uint256 amount =
            500 * 10 ** 6;

        usdc.approve(
            alice,
            amount
        );

        assertEq(
            usdc.allowance(
                address(this),
                alice
            ),
            amount
        );
    }

    function testTransferFrom() public {

        uint256 amount =
            1_000 * 10 ** 6;

        usdc.transfer(
            alice,
            amount
        );

        vm.prank(alice);

        usdc.approve(
            address(this),
            amount
        );

        usdc.transferFrom(
            alice,
            bob,
            amount
        );

        assertEq(
            usdc.balanceOf(alice),
            0
        );

        assertEq(
            usdc.balanceOf(bob),
            amount
        );
    }

    function testMint() public {

        uint256 amount =
            5_000 * 10 ** 6;

        usdc.mint(
            alice,
            amount
        );

        assertEq(
            usdc.balanceOf(alice),
            amount
        );
    }
}