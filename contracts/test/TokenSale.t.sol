// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {MockUSDC} from "../src/mocks/MockUSDC.sol";
import {LaunchToken} from "../src/LaunchToken.sol";
import {AllocationManager} from "../src/AllocationManager.sol";
import {TokenSale} from "../src/TokenSale.sol";

contract TokenSaleTest is Test {

    MockUSDC usdc;
    LaunchToken launchToken;
    AllocationManager allocationManager;
    TokenSale sale;

    address alice;
    address bob;

    uint256 saleStart;
    uint256 saleEnd;

    uint256 constant PRICE =
        100_000;

    uint256 constant TOKEN_CAP =
        20_000_000 ether;


    function setUp() public {

        // --------------------------------------------------------
        // Deploy payment token
        // --------------------------------------------------------

        usdc = new MockUSDC();


        // --------------------------------------------------------
        // Deploy sale token
        // --------------------------------------------------------

        launchToken = new LaunchToken(
            "Example Token",
            "EXM",
            100_000_000 ether,
            address(this), // creator
            address(this), // treasury
            address(this), // liquidity receiver
            address(this), // factory
            200,           // buy tax
            300,           // sell tax
            5_000,         // creator share
            2_000,         // treasury share
            2_000,         // liquidity share
            1_000          // burn share
        );


        // --------------------------------------------------------
        // Create users
        // --------------------------------------------------------

        alice = makeAddr("alice");
        bob = makeAddr("bob");


        // --------------------------------------------------------
        // Give users USDC
        // --------------------------------------------------------

        usdc.mint(
            alice,
            100_000 * 10 ** 6
        );

        usdc.mint(
            bob,
            100_000 * 10 ** 6
        );


        // --------------------------------------------------------
        // Sale timing
        // --------------------------------------------------------

        saleStart =
            block.timestamp + 1 days;

        saleEnd =
            saleStart + 7 days;


        // --------------------------------------------------------
        // Deploy AllocationManager
        // --------------------------------------------------------

        allocationManager =
            new AllocationManager(
                TOKEN_CAP
            );


        // --------------------------------------------------------
        // Deploy TokenSale
        // --------------------------------------------------------

        sale = new TokenSale(
            address(usdc),
            address(launchToken),
            address(allocationManager),
            saleStart,
            saleEnd,
            PRICE,
            TOKEN_CAP
        );


        // --------------------------------------------------------
        // Connect AllocationManager -> TokenSale
        // --------------------------------------------------------

        allocationManager.setSale(
            address(sale)
        );


        // --------------------------------------------------------
        // Fund TokenSale with sale tokens
        // --------------------------------------------------------

        launchToken.transfer(
            address(sale),
            TOKEN_CAP
        );
    }


    // ============================================================
    // CONFIGURATION
    // ============================================================

    function testSaleConfiguration()
        public
        view
    {
        assertEq(
            address(sale.paymentToken()),
            address(usdc)
        );

        assertEq(
            address(sale.saleToken()),
            address(launchToken)
        );

        assertEq(
            address(sale.allocationManager()),
            address(allocationManager)
        );

        assertEq(
            sale.pricePerToken(),
            PRICE
        );

        assertEq(
            sale.tokenCap(),
            TOKEN_CAP
        );

        assertEq(
            allocationManager.sale(),
            address(sale)
        );

        assertEq(
            allocationManager.allocationPool(),
            TOKEN_CAP
        );
    }


    // ============================================================
    // BUYING
    // ============================================================

    function testCannotBuyBeforeSaleStarts()
        public
    {
        uint256 amount =
            1_000 ether;

        uint256 payment =
            sale.calculatePayment(
                amount
            );

        vm.startPrank(alice);

        usdc.approve(
            address(sale),
            payment
        );

        vm.expectRevert(
            TokenSale.SaleNotStarted.selector
        );

        sale.buy(
            amount
        );

        vm.stopPrank();
    }


    function testBuy()
        public
    {
        vm.warp(
            saleStart
        );

        uint256 tokenAmount =
            1_000 ether;

        uint256 expectedPayment =
            100 * 10 ** 6;

        vm.startPrank(alice);

        usdc.approve(
            address(sale),
            expectedPayment
        );

        sale.buy(
            tokenAmount
        );

        vm.stopPrank();


        // TokenSale accounting

        assertEq(
            sale.purchased(alice),
            tokenAmount
        );

        assertEq(
            sale.contributed(alice),
            expectedPayment
        );

        assertEq(
            sale.totalTokensRequested(),
            tokenAmount
        );

        assertEq(
            sale.totalPaymentReceived(),
            expectedPayment
        );


        // Payment actually received

        assertEq(
            usdc.balanceOf(address(sale)),
            expectedPayment
        );


        // AllocationManager accounting

        assertEq(
            allocationManager.requested(alice),
            tokenAmount
        );

        assertEq(
            allocationManager.totalRequested(),
            tokenAmount
        );
    }


    function testBuyMultipleTimes()
        public
    {
        vm.warp(
            saleStart
        );

        uint256 firstPurchase =
            500 ether;

        uint256 secondPurchase =
            700 ether;

        uint256 firstPayment =
            50 * 10 ** 6;

        uint256 secondPayment =
            70 * 10 ** 6;

        vm.startPrank(alice);

        usdc.approve(
            address(sale),
            120 * 10 ** 6
        );

        sale.buy(
            firstPurchase
        );

        sale.buy(
            secondPurchase
        );

        vm.stopPrank();


        assertEq(
            sale.purchased(alice),
            1_200 ether
        );

        assertEq(
            sale.contributed(alice),
            firstPayment + secondPayment
        );


        // AllocationManager should contain
        // Alice's TOTAL request, not two
        // separate participants.

        assertEq(
            allocationManager.requested(alice),
            1_200 ether
        );

        assertEq(
            allocationManager.getParticipantCount(),
            1
        );
    }


    // ============================================================
    // OVERSUBSCRIPTION
    // ============================================================

    function testOversubscriptionIsAllowed()
        public
    {
        vm.warp(
            saleStart
        );


        uint256 aliceAmount =
            15_000_000 ether;

        uint256 bobAmount =
            15_000_000 ether;


        uint256 alicePayment =
            sale.calculatePayment(
                aliceAmount
            );

        uint256 bobPayment =
            sale.calculatePayment(
                bobAmount
            );


        // Give users enough USDC.

        usdc.mint(
            alice,
            alicePayment
        );

        usdc.mint(
            bob,
            bobPayment
        );


        vm.startPrank(alice);

        usdc.approve(
            address(sale),
            alicePayment
        );

        sale.buy(
            aliceAmount
        );

        vm.stopPrank();


        vm.startPrank(bob);

        usdc.approve(
            address(sale),
            bobPayment
        );

        sale.buy(
            bobAmount
        );

        vm.stopPrank();


        // Total demand is 30M.

        assertEq(
            sale.totalTokensRequested(),
            30_000_000 ether
        );


        // But the allocation pool is only 20M.

        assertEq(
            allocationManager.allocationPool(),
            TOKEN_CAP
        );


        // Oversubscription is therefore:

        assertGt(
            allocationManager.totalRequested(),
            allocationManager.allocationPool()
        );
    }


    // ============================================================
    // SALE TIMING
    // ============================================================

    function testCannotBuyAfterSaleEnds()
        public
    {
        vm.warp(
            saleEnd + 1
        );

        vm.startPrank(alice);

        usdc.approve(
            address(sale),
            100 * 10 ** 6
        );

        vm.expectRevert(
            TokenSale.SaleEnded.selector
        );

        sale.buy(
            1_000 ether
        );

        vm.stopPrank();
    }


    // ============================================================
    // FINALIZATION
    // ============================================================

    function testFinalize()
        public
    {
        vm.warp(
            saleStart
        );


        uint256 amount =
            1_000 ether;

        uint256 payment =
            sale.calculatePayment(
                amount
            );


        vm.startPrank(alice);

        usdc.approve(
            address(sale),
            payment
        );

        sale.buy(
            amount
        );

        vm.stopPrank();


        vm.warp(
            saleEnd + 1
        );


        sale.finalize();


        assertTrue(
            sale.finalized()
        );

        assertTrue(
            allocationManager.finalized()
        );


        assertEq(
            allocationManager.allocation(alice),
            amount
        );
    }


    // ============================================================
    // PRO-RATA ALLOCATION
    // ============================================================

    function testProRataAllocation()
        public
    {
        vm.warp(
            saleStart
        );


        uint256 aliceAmount =
            15_000_000 ether;

        uint256 bobAmount =
            15_000_000 ether;


        uint256 alicePayment =
            sale.calculatePayment(
                aliceAmount
            );

        uint256 bobPayment =
            sale.calculatePayment(
                bobAmount
            );


        usdc.mint(
            alice,
            alicePayment
        );

        usdc.mint(
            bob,
            bobPayment
        );


        vm.startPrank(alice);

        usdc.approve(
            address(sale),
            alicePayment
        );

        sale.buy(
            aliceAmount
        );

        vm.stopPrank();


        vm.startPrank(bob);

        usdc.approve(
            address(sale),
            bobPayment
        );

        sale.buy(
            bobAmount
        );

        vm.stopPrank();


        vm.warp(
            saleEnd + 1
        );


        sale.finalize();


        /*
            Total requested:

                30M

            Allocation pool:

                20M

            Alice requested:

                15M

            Therefore:

                15M / 30M × 20M
                =
                10M
        */

        assertEq(
            allocationManager.allocation(alice),
            10_000_000 ether
        );


        /*
            Bob has the same request.

            Therefore Bob also receives 10M.
        */

        assertEq(
            allocationManager.allocation(bob),
            10_000_000 ether
        );


        assertEq(
            sale.totalTokensAllocated(),
            TOKEN_CAP
        );
    }


    // ============================================================
    // CLAIM
    // ============================================================

    function testClaimWithoutOversubscription()
        public
    {
        vm.warp(
            saleStart
        );


        uint256 tokenAmount =
            1_000 ether;

        uint256 payment =
            100 * 10 ** 6;


        vm.startPrank(alice);

        usdc.approve(
            address(sale),
            payment
        );

        sale.buy(
            tokenAmount
        );

        vm.stopPrank();


        vm.warp(
            saleEnd + 1
        );


        sale.finalize();


        uint256 balanceBefore =
            launchToken.balanceOf(alice);


        vm.prank(alice);

        sale.claim();


        uint256 balanceAfter =
            launchToken.balanceOf(alice);


        assertEq(
            balanceAfter - balanceBefore,
            tokenAmount
        );


        assertTrue(
            sale.claimed(alice)
        );


        assertEq(
            sale.totalTokensClaimed(),
            tokenAmount
        );
    }


    function testClaimWithOversubscription()
        public
    {
        vm.warp(
            saleStart
        );


        uint256 aliceAmount =
            15_000_000 ether;

        uint256 bobAmount =
            15_000_000 ether;


        uint256 alicePayment =
            sale.calculatePayment(
                aliceAmount
            );

        uint256 bobPayment =
            sale.calculatePayment(
                bobAmount
            );


        usdc.mint(
            alice,
            alicePayment
        );

        usdc.mint(
            bob,
            bobPayment
        );


        vm.startPrank(alice);

        usdc.approve(
            address(sale),
            alicePayment
        );

        sale.buy(
            aliceAmount
        );

        vm.stopPrank();


        vm.startPrank(bob);

        usdc.approve(
            address(sale),
            bobPayment
        );

        sale.buy(
            bobAmount
        );

        vm.stopPrank();


        vm.warp(
            saleEnd + 1
        );


        sale.finalize();


        uint256 aliceTokenBefore =
            launchToken.balanceOf(alice);

        uint256 aliceUsdcBefore =
            usdc.balanceOf(alice);


        vm.prank(alice);

        sale.claim();


        uint256 aliceTokenAfter =
            launchToken.balanceOf(alice);

        uint256 aliceUsdcAfter =
            usdc.balanceOf(alice);


        // Alice receives 10M tokens.

        assertEq(
            aliceTokenAfter - aliceTokenBefore,
            10_000_000 ether
        );


        /*
            Alice paid for 15M.

            She receives 10M.

            Therefore she gets a refund
            for 5M.
        */

        uint256 expectedRefund =
            sale.calculatePayment(
                5_000_000 ether
            );


        assertEq(
            aliceUsdcAfter - aliceUsdcBefore,
            expectedRefund
        );
    }


    // ============================================================
    // CLAIM PROTECTION
    // ============================================================

    function testCannotClaimBeforeFinalization()
        public
    {
        vm.warp(
            saleStart
        );


        uint256 tokenAmount =
            1_000 ether;

        uint256 payment =
            sale.calculatePayment(
                tokenAmount
            );


        vm.startPrank(alice);

        usdc.approve(
            address(sale),
            payment
        );

        sale.buy(
            tokenAmount
        );


        vm.expectRevert(
            TokenSale
                .AllocationManagerNotFinalized
                .selector
        );

        sale.claim();

        vm.stopPrank();
    }


    function testCannotClaimTwice()
        public
    {
        vm.warp(
            saleStart
        );


        uint256 tokenAmount =
            1_000 ether;

        uint256 payment =
            sale.calculatePayment(
                tokenAmount
            );


        vm.startPrank(alice);

        usdc.approve(
            address(sale),
            payment
        );

        sale.buy(
            tokenAmount
        );

        vm.stopPrank();


        vm.warp(
            saleEnd + 1
        );


        sale.finalize();


        vm.prank(alice);

        sale.claim();


        vm.prank(alice);

        vm.expectRevert(
            TokenSale.AlreadyClaimed.selector
        );

        sale.claim();
    }


    // ============================================================
    // WITHDRAW PAYMENT
    // ============================================================

    function testWithdrawPayment()
        public
    {
        vm.warp(
            saleStart
        );


        uint256 payment =
            100 * 10 ** 6;


        vm.startPrank(alice);

        usdc.approve(
            address(sale),
            payment
        );

        sale.buy(
            1_000 ether
        );

        vm.stopPrank();


        vm.warp(
            saleEnd + 1
        );


        sale.finalize();


        uint256 ownerBefore =
            usdc.balanceOf(address(this));


        sale.withdrawPayment();


        uint256 ownerAfter =
            usdc.balanceOf(address(this));


        assertEq(
            ownerAfter - ownerBefore,
            payment
        );


        assertEq(
            usdc.balanceOf(address(sale)),
            0
        );
    }


    // ============================================================
    // UNSOLD TOKENS
    // ============================================================

    function testWithdrawUnsoldTokens()
        public
    {
        vm.warp(
            saleStart
        );


        uint256 purchasedAmount =
            1_000 ether;

        uint256 payment =
            sale.calculatePayment(
                purchasedAmount
            );


        vm.startPrank(alice);

        usdc.approve(
            address(sale),
            payment
        );

        sale.buy(
            purchasedAmount
        );

        vm.stopPrank();


        vm.warp(
            saleEnd + 1
        );


        sale.finalize();


        /*
            Alice has 1,000 allocated.

            The remaining tokens are:

                TOKEN_CAP - 1,000
        */

        uint256 unsold =
            TOKEN_CAP
            - purchasedAmount;


        uint256 ownerBefore =
            launchToken.balanceOf(
                address(this)
            );


        sale.withdrawUnsoldTokens();


        uint256 ownerAfter =
            launchToken.balanceOf(
                address(this)
            );


        assertEq(
            ownerAfter - ownerBefore,
            unsold
        );


        /*
            Alice's allocated 1,000 tokens must
            remain inside the sale contract.
        */

        assertEq(
            sale.saleTokenBalance(),
            purchasedAmount
        );
    }


    // ============================================================
    // CALCULATIONS
    // ============================================================

    function testCalculatePayment()
        public
        view
    {
        uint256 tokenAmount =
            2_500 ether;


        uint256 payment =
            sale.calculatePayment(
                tokenAmount
            );


        assertEq(
            payment,
            250 * 10 ** 6
        );
    }


    function testRemainingTokens()
        public
        view
    {
        assertEq(
            sale.remainingTokens(),
            TOKEN_CAP
        );
    }
}