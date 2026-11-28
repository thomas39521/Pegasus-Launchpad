
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {LaunchToken} from "../src/LaunchToken.sol";
import {BondingCurve} from "../src/BondingCurve.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";

contract BondingCurveAccountingTest is Test {
    uint256 internal constant INITIAL_SUPPLY = 1_000_000 ether;
    uint256 internal constant INITIAL_TOKEN_RESERVE = 500_000 ether;
    uint256 internal constant INITIAL_PAYMENT_RESERVE = 100_000e6;
    uint256 internal constant GRADUATION_TARGET = 150_000e6;

    uint256 internal constant CURVE_FEE_BPS = 30;

    uint256 internal constant BUY_TAX_BPS = 200;
    uint256 internal constant SELL_TAX_BPS = 300;

    uint256 internal constant CREATOR_SHARE_BPS = 2_000;
    uint256 internal constant TREASURY_SHARE_BPS = 3_000;
    uint256 internal constant LIQUIDITY_SHARE_BPS = 4_000;
    uint256 internal constant BURN_SHARE_BPS = 1_000;

    address internal creator;
    address internal treasury;
    address internal liquidityReceiver;
    address internal trader;

    MockUSDC internal paymentToken;
    LaunchToken internal launchToken;
    BondingCurve internal curve;

    function setUp() public {
        creator = makeAddr("creator");
        treasury = makeAddr("treasury");
        liquidityReceiver = makeAddr("liquidityReceiver");
        trader = makeAddr("trader");

        vm.startPrank(creator);

        paymentToken = new MockUSDC();

        launchToken = new LaunchToken(
            "Pegasus Launch Token",
            "PEG",
            INITIAL_SUPPLY,
            creator,
            treasury,
            liquidityReceiver,
            address(this),
            BUY_TAX_BPS,
            SELL_TAX_BPS,
            CREATOR_SHARE_BPS,
            TREASURY_SHARE_BPS,
            LIQUIDITY_SHARE_BPS,
            BURN_SHARE_BPS
        );

        curve = new BondingCurve(
            address(launchToken),
            address(paymentToken),
            CURVE_FEE_BPS,
            GRADUATION_TARGET
        );

        launchToken.setTradingVenue(
            address(curve),
            true
        );

        launchToken.setTaxFreeTransfer(
            creator,
            address(curve),
            true
        );

        vm.stopPrank();

        vm.startPrank(creator);

        launchToken.approve(
            address(curve),
            INITIAL_TOKEN_RESERVE
        );

        paymentToken.approve(
            address(curve),
            INITIAL_PAYMENT_RESERVE
        );

        curve.initialize(
            INITIAL_TOKEN_RESERVE,
            INITIAL_PAYMENT_RESERVE
        );

        vm.stopPrank();

        paymentToken.mint(
            trader,
            1_000_000e6
        );

        vm.prank(creator);

        launchToken.transfer(
            trader,
            100_000 ether
        );
    }

    // =============================================================
    //                     BUY ACCOUNTING
    // =============================================================

    function testBuyReserveAccounting() public {
        uint256 paymentAmount = 1_000e6;

        uint256 previousTokenReserve =
            curve.saleTokenReserve();

        uint256 previousPaymentReserve =
            curve.paymentTokenReserve();

        uint256 previousTokenBalance =
            curve.tokenBalance();

        uint256 expectedTokenOut =
            curve.getAmountOutBuy(paymentAmount);

        uint256 traderTokenBefore =
            launchToken.balanceOf(trader);

        uint256 traderPaymentBefore =
            paymentToken.balanceOf(trader);

        vm.startPrank(trader);

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        uint256 actualTokenReceived =
            curve.buy(paymentAmount, 0);

        vm.stopPrank();

        uint256 traderTokenAfter =
            launchToken.balanceOf(trader);

        uint256 traderPaymentAfter =
            paymentToken.balanceOf(trader);

        assertEq(actualTokenReceived, expectedTokenOut);

        assertEq(
            traderTokenAfter - traderTokenBefore,
            expectedTokenOut
        );

        assertEq(
            traderPaymentBefore - traderPaymentAfter,
            paymentAmount
        );

        assertEq(
            curve.paymentTokenReserve(),
            previousPaymentReserve + paymentAmount
        );

        uint256 actualTokenDecrease =
            previousTokenBalance - curve.tokenBalance();

        assertEq(
            actualTokenDecrease,
            previousTokenReserve - curve.saleTokenReserve()
        );
    }

    // =============================================================
    //                       BUY QUOTE
    // =============================================================

    function testBuyQuoteIncludesTokenTax() public view {
        uint256 paymentAmount = 1_000e6;

        uint256 grossTokenAmount =
            _calculateGrossBuyAmount(paymentAmount);

        uint256 expectedTax =
            grossTokenAmount * BUY_TAX_BPS / 10_000;

        uint256 expectedNet =
            grossTokenAmount - expectedTax;

        uint256 quotedAmount =
            curve.getAmountOutBuy(paymentAmount);

        assertEq(quotedAmount, expectedNet);
    }

    // =============================================================
    //                       SELL QUOTE
    // =============================================================

    function testSellQuoteIncludesSellTax() public view {
        uint256 grossTokenAmount = 1_000 ether;

        uint256 expectedTax =
            grossTokenAmount * SELL_TAX_BPS / 10_000;

        uint256 expectedNet =
            grossTokenAmount - expectedTax;

        uint256 quotedPayment =
            curve.getAmountOutSell(grossTokenAmount);

        uint256 effectiveToken =
            expectedNet * (10_000 - CURVE_FEE_BPS) / 10_000;

        // The full net token amount enters the reserve.
        uint256 expectedPayment =
            INITIAL_PAYMENT_RESERVE *
            effectiveToken /
            (INITIAL_TOKEN_RESERVE + expectedNet);

        assertEq(quotedPayment, expectedPayment);
    }

    // =============================================================
    //                     SELL ACCOUNTING
    // =============================================================

    function testSellReserveAccounting() public {
        uint256 grossTokenAmount = 1_000 ether;

        uint256 previousTokenReserve =
            curve.saleTokenReserve();

        uint256 previousPaymentReserve =
            curve.paymentTokenReserve();

        uint256 previousCurveTokenBalance =
            curve.tokenBalance();

        uint256 previousTraderTokenBalance =
            launchToken.balanceOf(trader);

        uint256 previousTraderPaymentBalance =
            paymentToken.balanceOf(trader);

        uint256 expectedPayment =
            curve.getAmountOutSell(grossTokenAmount);

        vm.startPrank(trader);

        launchToken.approve(
            address(curve),
            grossTokenAmount
        );

        uint256 actualPayment =
            curve.sell(grossTokenAmount, 0);

        vm.stopPrank();

        assertEq(actualPayment, expectedPayment);

        assertEq(
            previousTraderTokenBalance - launchToken.balanceOf(trader),
            grossTokenAmount
        );

        assertEq(
            paymentToken.balanceOf(trader) - previousTraderPaymentBalance,
            expectedPayment
        );

        uint256 expectedSellTax =
            grossTokenAmount * SELL_TAX_BPS / 10_000;

        uint256 expectedNetTokenAmount =
            grossTokenAmount - expectedSellTax;

        uint256 actualCurveTokenIncrease =
            curve.tokenBalance() - previousCurveTokenBalance;

        assertEq(
            actualCurveTokenIncrease,
            expectedNetTokenAmount
        );

        assertEq(
            curve.saleTokenReserve(),
            previousTokenReserve + expectedNetTokenAmount
        );

        assertEq(
            curve.paymentTokenReserve(),
            previousPaymentReserve - expectedPayment
        );
    }

    // =============================================================
    //                       DONATIONS
    // =============================================================

    function testDirectPaymentDonationDoesNotIncreaseTrackedReserve()
        public
    {
        uint256 donationAmount = 1_000e6;

        uint256 previousTrackedReserve =
            curve.paymentTokenReserve();

        uint256 previousActualBalance =
            paymentToken.balanceOf(address(curve));

        vm.prank(trader);

        paymentToken.transfer(
            address(curve),
            donationAmount
        );

        assertEq(
            curve.paymentTokenReserve(),
            previousTrackedReserve
        );

        assertEq(
            paymentToken.balanceOf(address(curve)),
            previousActualBalance + donationAmount
        );

        assertGe(
            paymentToken.balanceOf(address(curve)),
            curve.paymentTokenReserve()
        );
    }

    function testDirectSaleTokenDonationDoesNotIncreaseTrackedReserve()
        public
    {
        uint256 donationAmount = 1_000 ether;

        uint256 previousTrackedReserve =
            curve.saleTokenReserve();

        uint256 previousActualBalance =
            launchToken.balanceOf(address(curve));

        vm.prank(creator);

        launchToken.setTaxFreeTransfer(
            trader,
            address(curve),
            true
        );

        vm.prank(trader);

        launchToken.transfer(
            address(curve),
            donationAmount
        );

        assertEq(
            curve.saleTokenReserve(),
            previousTrackedReserve
        );

        assertEq(
            launchToken.balanceOf(address(curve)),
            previousActualBalance + donationAmount
        );

        assertGe(
            launchToken.balanceOf(address(curve)),
            curve.saleTokenReserve()
        );
    }

    // =============================================================
    //                    RESERVE BACKING
    // =============================================================

    function testTrackedReservesNeverExceedActualBalances()
        public
        view
    {
        assertLe(
            curve.saleTokenReserve(),
            launchToken.balanceOf(address(curve))
        );

        assertLe(
            curve.paymentTokenReserve(),
            paymentToken.balanceOf(address(curve))
        );
    }

    // =============================================================
    //                        SPOT PRICE
    // =============================================================

    function testSpotPriceUsesTrackedReserves() public view {
        uint256 expectedSpotPrice =
            curve.paymentTokenReserve() *
            1e18 /
            curve.saleTokenReserve();

        assertEq(curve.spotPrice(), expectedSpotPrice);
    }

    // =============================================================
    //                           K
    // =============================================================

    function testCurrentKUsesTrackedReserves() public view {
        uint256 expectedK =
            curve.saleTokenReserve() *
            curve.paymentTokenReserve();

        assertEq(curve.currentK(), expectedK);
    }

    // =============================================================
    //                        HELPERS
    // =============================================================

    function _calculateGrossBuyAmount(
        uint256 paymentAmount
    )
        internal
        view
        returns (uint256)
    {
        uint256 effectivePayment =
            paymentAmount * (10_000 - CURVE_FEE_BPS) / 10_000;

        // Full payment enters the reserve.
        uint256 denominator =
            INITIAL_PAYMENT_RESERVE + paymentAmount;

        uint256 numerator =
            INITIAL_TOKEN_RESERVE * effectivePayment;

        return numerator / denominator;
    }
}
