
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {Sale} from "../src/Sale.sol";
import {LaunchToken} from "../src/LaunchToken.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";

contract SaleTest is Test {
    Sale public sale;
    LaunchToken public saleToken;
    MockUSDC public usdc;

    address public owner = address(0x1001);
    address public alice = address(0x2001);
    address public bob = address(0x2002);
    address public attacker = address(0x9999);
    address public treasury = address(0x3001);

    uint256 public constant TOKEN_SUPPLY = 1_000_000 ether;
    uint256 public constant PRICE_PER_TOKEN = 1e6;
    uint256 public constant SALE_ALLOCATION = 100_000 ether;
    uint256 public constant MIN_PURCHASE = 10 ether;
    uint256 public constant MAX_PURCHASE_PER_WALLET = 1_000 ether;

    uint256 public constant START_TIME = 1_800_000_000;
    uint256 public constant END_TIME = 1_800_086_400;

    function setUp() public {
        usdc = new MockUSDC();

        vm.warp(START_TIME - 1 days);

        vm.prank(owner);
        saleToken = new LaunchToken(
            "Sale Token",
            "SALE",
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

        // Sale owner is address(this), because this test contract
        // deploys the Sale contract.
        sale = new Sale(
            address(saleToken),
            address(usdc),
            PRICE_PER_TOKEN,
            START_TIME,
            END_TIME,
            MIN_PURCHASE,
            MAX_PURCHASE_PER_WALLET,
            SALE_ALLOCATION
        );

        usdc.mint(alice, 100_000 * 1e6);
        usdc.mint(bob, 100_000 * 1e6);

        vm.startPrank(alice);
        usdc.approve(address(sale), type(uint256).max);
        vm.stopPrank();

        vm.startPrank(bob);
        usdc.approve(address(sale), type(uint256).max);
        vm.stopPrank();

        // Transfer sale inventory from the token creator.
        vm.prank(owner);
        saleToken.transfer(address(this), SALE_ALLOCATION);

        // Fund the sale as its owner.
        saleToken.approve(address(sale), SALE_ALLOCATION);
        sale.fund(SALE_ALLOCATION);
    }

    // =============================================================
    // INITIAL CONFIGURATION
    // =============================================================

    function testInitialConfiguration() public view {
        assertEq(address(sale.saleToken()), address(saleToken));
        assertEq(address(sale.paymentToken()), address(usdc));
        assertEq(sale.pricePerToken(), PRICE_PER_TOKEN);
        assertEq(sale.startTime(), START_TIME);
        assertEq(sale.endTime(), END_TIME);
        assertTrue(sale.saleActive());
        assertFalse(sale.cancelled());
    }

    // =============================================================
    // FUNDING
    // =============================================================

    function testOwnerFundsSaleInventory() public view {
        assertEq(sale.saleTokenInventory(), SALE_ALLOCATION);
    }

    // =============================================================
    // BUY TOKENS
    // =============================================================

    function testBuyTokens() public {
        vm.warp(START_TIME);

        uint256 amount = 100 ether;

        vm.prank(alice);
        sale.buy(amount);

        assertEq(sale.purchasedBy(alice), amount);
        assertEq(saleToken.balanceOf(alice), amount);
        assertEq(sale.totalTokensSold(), amount);

        assertEq(
            sale.totalPaymentCollected(),
            100 * 1e6
        );
    }

    function testCalculatePayment() public view {
        assertEq(
            sale.calculatePayment(100 ether),
            100 * 1e6
        );
    }

    // =============================================================
    // SALE TIME RESTRICTIONS
    // =============================================================

    function testCannotBuyBeforeSaleStarts() public {
        vm.warp(START_TIME - 1);

        vm.expectRevert(Sale.SaleNotStarted.selector);
        vm.prank(alice);
        sale.buy(100 ether);
    }

    function testCannotBuyAfterSaleEnds() public {
        vm.warp(END_TIME);

        vm.expectRevert(Sale.SaleEnded.selector);
        vm.prank(alice);
        sale.buy(100 ether);
    }

    // =============================================================
    // PURCHASE RESTRICTIONS
    // =============================================================

    function testCannotBuyBelowMinimum() public {
        vm.warp(START_TIME);

        vm.expectRevert();
        vm.prank(alice);
        sale.buy(1 ether);
    }

    function testCannotExceedWalletLimit() public {
        vm.warp(START_TIME);

        vm.prank(alice);
        sale.buy(MAX_PURCHASE_PER_WALLET);

        vm.expectRevert(Sale.WalletLimitExceeded.selector);
        vm.prank(alice);
        sale.buy(MIN_PURCHASE);
    }

    
    function testCannotBuyWithoutEnoughInventory() public {
        // Give the second sale enough time for deployment and funding.
        uint256 secondSaleStart = block.timestamp + 1 days;
        uint256 secondSaleEnd = secondSaleStart + 1 days;

        Sale inventoryTestSale = new Sale(
            address(saleToken),
            address(usdc),
            PRICE_PER_TOKEN,
            secondSaleStart,
            secondSaleEnd,
            MIN_PURCHASE,
            SALE_ALLOCATION + 1,
            SALE_ALLOCATION + 1
        );

        // Transfer only SALE_ALLOCATION tokens to this test contract.
        vm.prank(owner);
        saleToken.transfer(address(this), SALE_ALLOCATION);

        // Fund the second sale with fewer tokens than its maximum allocation.
        saleToken.approve(
            address(inventoryTestSale),
            SALE_ALLOCATION
        );

        inventoryTestSale.fund(SALE_ALLOCATION);

        // Give the attacker enough USDC.
        usdc.mint(attacker, 200_000 * 1e6);

        vm.prank(attacker);
        usdc.approve(
            address(inventoryTestSale),
            type(uint256).max
        );

        // Start the second sale.
        vm.warp(secondSaleStart + 1);

        // The requested amount exceeds the actual inventory by one token.
        vm.expectRevert(
            Sale.InsufficientInventory.selector
        );

        vm.prank(attacker);
        inventoryTestSale.buy(SALE_ALLOCATION + 1);
    }


    // =============================================================
    // PAUSING
    // =============================================================

    function testCannotBuyWhenSaleIsPaused() public {
        sale.setSaleActive(false);

        vm.warp(START_TIME);

        vm.expectRevert(Sale.SaleNotActive.selector);
        vm.prank(alice);
        sale.buy(100 ether);
    }

    function testOnlyOwnerCanPauseSale() public {
        vm.expectRevert(Sale.NotOwner.selector);
        vm.prank(attacker);
        sale.setSaleActive(false);
    }

    // =============================================================
    // CANCELLATION
    // =============================================================

    function testCancelSale() public {
        sale.cancelSale();

        assertTrue(sale.cancelled());
        assertFalse(sale.saleActive());
    }

    function testOnlyOwnerCanCancelSale() public {
        vm.expectRevert(Sale.NotOwner.selector);
        vm.prank(attacker);
        sale.cancelSale();
    }

    // =============================================================
    // PROCEEDS WITHDRAWAL
    // =============================================================

    function testWithdrawProceeds() public {
        vm.warp(START_TIME);

        vm.prank(alice);
        sale.buy(100 ether);

        uint256 ownerBalanceBefore = usdc.balanceOf(owner);

        sale.withdrawProceeds(owner);

        assertEq(
            usdc.balanceOf(owner),
            ownerBalanceBefore + 100 * 1e6
        );
    }

    function testOnlyOwnerCanWithdrawProceeds() public {
        vm.expectRevert(Sale.NotOwner.selector);
        vm.prank(attacker);
        sale.withdrawProceeds(attacker);
    }

    // =============================================================
    // UNSOLD TOKEN WITHDRAWAL
    // =============================================================

    function testWithdrawUnsoldTokensAfterSaleEnds() public {
        vm.warp(END_TIME);

        uint256 ownerBalanceBefore = saleToken.balanceOf(owner);

        sale.withdrawUnsoldTokens(owner);

        assertEq(
            saleToken.balanceOf(owner),
            ownerBalanceBefore + SALE_ALLOCATION
        );
    }

    function testCannotWithdrawUnsoldTokensBeforeSaleEnds()
        public
    {
        vm.warp(START_TIME);

        vm.expectRevert();
        sale.withdrawUnsoldTokens(owner);
    }

    // =============================================================
    // REMAINING TOKENS
    // =============================================================

    function testRemainingTokens() public view {
        assertEq(
            sale.remainingTokens(),
            SALE_ALLOCATION
        );
    }
}
