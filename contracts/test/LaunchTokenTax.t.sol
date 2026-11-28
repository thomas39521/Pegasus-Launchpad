// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {LaunchToken} from "../src/LaunchToken.sol";

contract LaunchTokenTaxTest is Test {
    uint256 internal constant INITIAL_SUPPLY =
        1_000_000 ether;

    uint256 internal constant BUY_TAX_BPS =
        200;

    uint256 internal constant SELL_TAX_BPS =
        300;

    uint256 internal constant CREATOR_SHARE_BPS =
        2_000;

    uint256 internal constant TREASURY_SHARE_BPS =
        3_000;

    uint256 internal constant LIQUIDITY_SHARE_BPS =
        4_000;

    uint256 internal constant BURN_SHARE_BPS =
        1_000;

    address internal creator;
    address internal treasury;
    address internal liquidityReceiver;

    address internal tradingVenue;
    address internal secondVenue;

    address internal buyer;
    address internal seller;
    address internal user;

    LaunchToken internal token;

    function setUp() public {
        creator =
            makeAddr("creator");

        treasury =
            makeAddr("treasury");

        liquidityReceiver =
            makeAddr("liquidityReceiver");

        tradingVenue =
            makeAddr("tradingVenue");

        secondVenue =
            makeAddr("secondVenue");

        buyer =
            makeAddr("buyer");

        seller =
            makeAddr("seller");

        user =
            makeAddr("user");

        vm.prank(creator);

        token = new LaunchToken(
            "Pegasus Launch Token",
            "PEG",
            INITIAL_SUPPLY,
            creator,
            treasury,
            liquidityReceiver,
            address(this), // factory_
            BUY_TAX_BPS,
            SELL_TAX_BPS,
            CREATOR_SHARE_BPS,
            TREASURY_SHARE_BPS,
            LIQUIDITY_SHARE_BPS,
            BURN_SHARE_BPS
        );

        /*
         * Fund buyer and seller.
         *
         * creator -> user is a normal transfer because
         * neither address is a trading venue.
         */
        vm.startPrank(creator);

        token.transfer(
            buyer,
            100_000 ether
        );

        token.transfer(
            seller,
            100_000 ether
        );

        vm.stopPrank();
    }

    // =============================================================
    //                     INITIAL STATE
    // =============================================================

    function testInitialState()
        public
        view
    {
        assertEq(
            token.name(),
            "Pegasus Launch Token"
        );

        assertEq(
            token.symbol(),
            "PEG"
        );

        assertEq(
            token.decimals(),
            18
        );

        assertEq(
            token.totalSupply(),
            INITIAL_SUPPLY
        );

        assertEq(
            token.creator(),
            creator
        );

        assertEq(
            token.treasury(),
            treasury
        );

        assertEq(
            token.liquidityReceiver(),
            liquidityReceiver
        );

        assertEq(
            token.buyTaxBps(),
            BUY_TAX_BPS
        );

        assertEq(
            token.sellTaxBps(),
            SELL_TAX_BPS
        );
    }

    // =============================================================
    //                   NORMAL TRANSFERS
    // =============================================================

    function testNormalTransferHasNoTax()
        public
    {
        uint256 amount =
            1_000 ether;

        uint256 senderBefore =
            token.balanceOf(buyer);

        uint256 recipientBefore =
            token.balanceOf(user);

        vm.prank(buyer);

        token.transfer(
            user,
            amount
        );

        assertEq(
            token.balanceOf(buyer),
            senderBefore - amount
        );

        assertEq(
            token.balanceOf(user),
            recipientBefore + amount
        );

        assertEq(
            token.totalTaxCollected(),
            0
        );
    }

    // =============================================================
    //                    TRADING VENUE
    // =============================================================

    function testOnlyCreatorCanConfigureTradingVenue()
        public
    {
        vm.expectRevert();

        vm.prank(user);

        token.setTradingVenue(
            tradingVenue,
            true
        );
    }

    function testTradingVenueCanBeEnabled()
        public
    {
        vm.prank(creator);

        token.setTradingVenue(
            tradingVenue,
            true
        );

        assertTrue(
            token.isTradingVenue(
                tradingVenue
            )
        );
    }

    function testTradingVenueCanBeConfiguredTwice()
        public
    {
        vm.startPrank(creator);

        token.setTradingVenue(
            tradingVenue,
            true
        );

        // Repeating the same configuration is allowed.
        token.setTradingVenue(
            tradingVenue,
            true
        );

        vm.stopPrank();

        assertTrue(
            token.isTradingVenue(tradingVenue)
        );
    }

    function testTradingVenueCanBeDisabled()
        public
    {
        vm.startPrank(creator);

        token.setTradingVenue(
            tradingVenue,
            true
        );

        token.setTradingVenue(
            tradingVenue,
            false
        );

        vm.stopPrank();

        assertFalse(
            token.isTradingVenue(
                tradingVenue
            )
        );
    }

    // =============================================================
    //                         BUY TAX
    // =============================================================

    function testBuyTaxIsApplied()
        public
    {
        _configureTradingVenue();

        uint256 fundingAmount =
            100_000 ether;

        /*
         * Fund the venue without paying sell tax.
         */
        vm.prank(creator);

        token.transfer(
            tradingVenue,
            fundingAmount
        );

        uint256 amount =
            10_000 ether;

        uint256 expectedTax =
            amount *
            BUY_TAX_BPS /
            10_000;

        uint256 expectedReceived =
            amount -
            expectedTax;

        uint256 buyerBefore =
            token.balanceOf(buyer);

        vm.prank(tradingVenue);

        token.transfer(
            buyer,
            amount
        );

        assertEq(
            token.balanceOf(buyer),
            buyerBefore +
            expectedReceived
        );

        assertEq(
            token.totalBuyTaxCollected(),
            expectedTax
        );

        assertEq(
            token.totalSellTaxCollected(),
            0
        );
    }

    function testBuyTaxIsDistributedCorrectly()
        public
    {
        _configureTradingVenue();

        vm.prank(creator);

        token.transfer(
            tradingVenue,
            100_000 ether
        );

        uint256 amount =
            10_000 ether;

        uint256 taxAmount =
            amount *
            BUY_TAX_BPS /
            10_000;

        (
            uint256 expectedCreator,
            uint256 expectedTreasury,
            uint256 expectedLiquidity,
            uint256 expectedBurn
        ) = _calculateDistribution(taxAmount);

        uint256 creatorBefore =
            token.balanceOf(creator);

        uint256 treasuryBefore =
            token.balanceOf(treasury);

        uint256 liquidityBefore =
            token.balanceOf(liquidityReceiver);

        uint256 totalSupplyBefore =
            token.totalSupply();

        vm.prank(tradingVenue);

        token.transfer(
            buyer,
            amount
        );

        assertEq(
            token.balanceOf(creator),
            creatorBefore +
            expectedCreator
        );

        assertEq(
            token.balanceOf(treasury),
            treasuryBefore +
            expectedTreasury
        );

        assertEq(
            token.balanceOf(liquidityReceiver),
            liquidityBefore +
            expectedLiquidity
        );

        assertEq(
            totalSupplyBefore -
            token.totalSupply(),
            expectedBurn
        );

        assertEq(
            token.totalBurned(),
            expectedBurn
        );
    }

    // =============================================================
    //                         SELL TAX
    // =============================================================

    function testSellTaxIsApplied()
        public
    {
        _configureTradingVenue();

        /*
         * Protocol funding is tax-free.
         */
        vm.prank(creator);

        token.transfer(
            tradingVenue,
            1_000 ether
        );

        uint256 amount =
            10_000 ether;

        /*
         * seller already owns 100,000 PEG from setUp().
         */
        uint256 expectedTax =
            amount *
            SELL_TAX_BPS /
            10_000;

        uint256 expectedReceived =
            amount -
            expectedTax;

        uint256 venueBeforeSell =
            token.balanceOf(tradingVenue);

        vm.prank(seller);

        token.transfer(
            tradingVenue,
            amount
        );

        assertEq(
            token.balanceOf(tradingVenue),
            venueBeforeSell +
            expectedReceived
        );

        assertEq(
            token.totalSellTaxCollected(),
            expectedTax
        );
    }

    function testSellTaxIsDistributedCorrectly()
        public
    {
        _configureTradingVenue();

        uint256 amount =
            10_000 ether;

        uint256 taxAmount =
            amount *
            SELL_TAX_BPS /
            10_000;

        (
            uint256 expectedCreator,
            uint256 expectedTreasury,
            uint256 expectedLiquidity,
            uint256 expectedBurn
        ) = _calculateDistribution(taxAmount);

        uint256 creatorBefore =
            token.balanceOf(creator);

        uint256 treasuryBefore =
            token.balanceOf(treasury);

        uint256 liquidityBefore =
            token.balanceOf(liquidityReceiver);

        uint256 totalSupplyBefore =
            token.totalSupply();

        vm.prank(seller);

        token.transfer(
            tradingVenue,
            amount
        );

        assertEq(
            token.balanceOf(creator),
            creatorBefore +
            expectedCreator
        );

        assertEq(
            token.balanceOf(treasury),
            treasuryBefore +
            expectedTreasury
        );

        assertEq(
            token.balanceOf(liquidityReceiver),
            liquidityBefore +
            expectedLiquidity
        );

        assertEq(
            totalSupplyBefore -
            token.totalSupply(),
            expectedBurn
        );

        assertEq(
            token.totalBurned(),
            expectedBurn
        );
    }

    // =============================================================
    //                    VENUE -> VENUE
    // =============================================================

    function testVenueToVenueTransferHasNoTax()
        public
    {
        _configureTradingVenue();

        vm.prank(creator);

        token.setTradingVenue(
            secondVenue,
            true
        );

        /*
         * Fund both venues without tax.
         */
        vm.startPrank(creator);

        token.transfer(
            tradingVenue,
            10_000 ether
        );

        token.transfer(
            secondVenue,
            10_000 ether
        );

        vm.stopPrank();

        uint256 amount =
            1_000 ether;

        uint256 secondVenueBefore =
            token.balanceOf(secondVenue);

        uint256 totalTaxBefore =
            token.totalTaxCollected();

        vm.prank(tradingVenue);

        token.transfer(
            secondVenue,
            amount
        );

        assertEq(
            token.balanceOf(secondVenue),
            secondVenueBefore +
            amount
        );

        /*
         * Funding was tax-free and venue -> venue
         * transfers are tax-free.
         */
        assertEq(
            token.totalTaxCollected(),
            totalTaxBefore
        );
    }

    // =============================================================
    //                    TAX-FREE TRANSFERS
    // =============================================================

    function testTaxFreeTransferBypassesTax()
        public
    {
        _configureTradingVenue();

        /*
         * Fund the trading venue.
         */
        vm.prank(creator);

        token.transfer(
            tradingVenue,
            100_000 ether
        );

        vm.prank(creator);

        token.setTaxFreeTransfer(
            tradingVenue,
            buyer,
            true
        );

        uint256 amount =
            10_000 ether;

        uint256 buyerBefore =
            token.balanceOf(buyer);

        uint256 totalTaxBefore =
            token.totalTaxCollected();

        vm.prank(tradingVenue);

        token.transfer(
            buyer,
            amount
        );

        assertEq(
            token.balanceOf(buyer),
            buyerBefore +
            amount
        );

        assertEq(
            token.totalTaxCollected(),
            totalTaxBefore
        );
    }

    function testOnlyCreatorCanConfigureTaxFreeTransfer()
        public
    {
        vm.expectRevert();

        vm.prank(user);

        token.setTaxFreeTransfer(
            tradingVenue,
            buyer,
            true
        );
    }

    function testTaxFreeTransferCanBeConfiguredTwice()
        public
    {
        vm.startPrank(creator);

        token.setTaxFreeTransfer(
            tradingVenue,
            buyer,
            true
        );

        // Repeating the same configuration is allowed.
        token.setTaxFreeTransfer(
            tradingVenue,
            buyer,
            true
        );

        vm.stopPrank();

        assertTrue(
            token.isTaxFreeTransfer(
                tradingVenue,
                buyer
            )
        );
    }

    function testTaxFreeTransferCanBeDisabled()
        public
    {
        vm.startPrank(creator);

        token.setTaxFreeTransfer(
            tradingVenue,
            buyer,
            true
        );

        token.setTaxFreeTransfer(
            tradingVenue,
            buyer,
            false
        );

        vm.stopPrank();

        assertFalse(
            token.isTaxFreeTransfer(
                tradingVenue,
                buyer
            )
        );
    }

    // =============================================================
    //                      TAX CALCULATIONS
    // =============================================================

    function testCalculateBuyTax()
        public
        view
    {
        uint256 amount =
            10_000 ether;

        uint256 expected =
            amount *
            BUY_TAX_BPS /
            10_000;

        assertEq(
            token.calculateBuyTax(amount),
            expected
        );
    }

    function testCalculateSellTax()
        public
        view
    {
        uint256 amount =
            10_000 ether;

        uint256 expected =
            amount *
            SELL_TAX_BPS /
            10_000;

        assertEq(
            token.calculateSellTax(amount),
            expected
        );
    }

    function testCalculateDistributionSumsToTax()
        public
        view
    {
        uint256 taxAmount =
            1_000 ether;

        (
            uint256 creatorAmount,
            uint256 treasuryAmount,
            uint256 liquidityAmount,
            uint256 burnAmount
        ) = _calculateDistribution(taxAmount);

        assertEq(
            creatorAmount +
            treasuryAmount +
            liquidityAmount +
            burnAmount,
            taxAmount
        );
    }

    // =============================================================
    //                       ZERO TAX
    // =============================================================

    function testZeroBuyTaxDoesNotCreateTax()
        public
    {
        vm.prank(creator);

        LaunchToken zeroTaxToken =
            new LaunchToken(
                "Zero Tax Token",
                "ZERO",
                INITIAL_SUPPLY,
                creator,
                treasury,
                liquidityReceiver,
                address(this), // factory_
                0,
                SELL_TAX_BPS,
                CREATOR_SHARE_BPS,
                TREASURY_SHARE_BPS,
                LIQUIDITY_SHARE_BPS,
                BURN_SHARE_BPS
            );
        vm.startPrank(creator);

        zeroTaxToken.setTradingVenue(
            tradingVenue,
            true
        );

        zeroTaxToken.setTaxFreeTransfer(
            creator,
            tradingVenue,
            true
        );

        zeroTaxToken.transfer(
            tradingVenue,
            100_000 ether
        );

        vm.stopPrank();

        uint256 amount =
            10_000 ether;

        vm.prank(tradingVenue);

        zeroTaxToken.transfer(
            buyer,
            amount
        );

        assertEq(
            zeroTaxToken.balanceOf(buyer),
            amount
        );

        assertEq(
            zeroTaxToken.totalBuyTaxCollected(),
            0
        );

        assertEq(
            zeroTaxToken.totalTaxCollected(),
            0
        );
    }

    function testZeroSellTaxDoesNotCreateTax()
        public
    {
        vm.prank(creator);

        LaunchToken zeroTaxToken =
            new LaunchToken(
                "Zero Sell Tax Token",
                "ZERO",
                INITIAL_SUPPLY,
                creator,
                treasury,
                liquidityReceiver,
                address(this), // factory_
                BUY_TAX_BPS,
                0,
                CREATOR_SHARE_BPS,
                TREASURY_SHARE_BPS,
                LIQUIDITY_SHARE_BPS,
                BURN_SHARE_BPS
            );

        vm.startPrank(creator);

        zeroTaxToken.setTradingVenue(
            tradingVenue,
            true
        );

        zeroTaxToken.setTaxFreeTransfer(
            creator,
            tradingVenue,
            true
        );

        zeroTaxToken.transfer(
            seller,
            10_000 ether
        );

        vm.stopPrank();

        vm.prank(seller);

        zeroTaxToken.transfer(
            tradingVenue,
            10_000 ether
        );

        assertEq(
            zeroTaxToken.totalSellTaxCollected(),
            0
        );

        assertEq(
            zeroTaxToken.totalTaxCollected(),
            0
        );
    }

    // =============================================================
    //                      INVALID INPUTS
    // =============================================================

    function testCannotConfigureZeroAddressTradingVenue()
        public
    {
        vm.prank(creator);

        vm.expectRevert(
            LaunchToken.ZeroAddress.selector
        );

        token.setTradingVenue(
            address(0),
            true
        );
    }

    function testCannotConfigureZeroAddressTaxFreeFrom()
        public
    {
        vm.prank(creator);

        vm.expectRevert(
            LaunchToken.ZeroAddress.selector
        );

        token.setTaxFreeTransfer(
            address(0),
            buyer,
            true
        );
    }

    function testCannotConfigureZeroAddressTaxFreeTo()
        public
    {
        vm.prank(creator);

        vm.expectRevert(
            LaunchToken.ZeroAddress.selector
        );

        token.setTaxFreeTransfer(
            seller,
            address(0),
            true
        );
    }

    // =============================================================
    //                    TEST DISTRIBUTION HELPER
    // =============================================================

    /// @dev Mirrors LaunchToken's distribution rounding:
    ///      the remainder after the first three allocations goes to burn.
    function _calculateDistribution(
        uint256 taxAmount
    )
        internal
        view
        returns (
            uint256 creatorAmount,
            uint256 treasuryAmount,
            uint256 liquidityAmount,
            uint256 burnAmount
        )
    {
        creatorAmount =
            taxAmount * token.creatorShareBps() / 10_000;

        treasuryAmount =
            taxAmount * token.treasuryShareBps() / 10_000;

        liquidityAmount =
            taxAmount * token.liquidityShareBps() / 10_000;

        burnAmount =
            taxAmount -
            creatorAmount -
            treasuryAmount -
            liquidityAmount;
    }

    // =============================================================
    //                         HELPERS
    // =============================================================

    function _configureTradingVenue()
        internal
    {
        vm.startPrank(creator);

        token.setTradingVenue(
            tradingVenue,
            true
        );

        /*
         * Protocol funding must be tax-free.
         */
        token.setTaxFreeTransfer(
            creator,
            tradingVenue,
            true
        );

        vm.stopPrank();
    }
}
