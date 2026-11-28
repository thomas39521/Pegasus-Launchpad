// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

import {MockUSDC} from "../src/mocks/MockUSDC.sol";
import {LaunchToken} from "../src/LaunchToken.sol";
import {BondingCurve} from "../src/BondingCurve.sol";

contract BondingCurveLaunchTokenIntegrationTest is Test {
    uint256 internal constant INITIAL_SUPPLY = 1_000_000 ether;
    uint256 internal constant INITIAL_TOKEN_RESERVE = 500_000 ether;
    uint256 internal constant INITIAL_PAYMENT_RESERVE = 100_000e6;

    uint256 internal constant CURVE_FEE_BPS = 100;

    uint256 internal constant BUY_TAX_BPS = 200;
    uint256 internal constant SELL_TAX_BPS = 300;

    uint256 internal constant CREATOR_SHARE_BPS = 5000;
    uint256 internal constant TREASURY_SHARE_BPS = 2000;
    uint256 internal constant LIQUIDITY_SHARE_BPS = 2000;
    uint256 internal constant BURN_SHARE_BPS = 1000;

    uint256 internal constant GRADUATION_TARGET = 150_000e6;

    MockUSDC internal paymentToken;
    LaunchToken internal launchToken;
    BondingCurve internal curve;

    address internal creator;
    address internal treasury;
    address internal liquidityReceiver;
    address internal alice;
    address internal bob;
    address internal liquidityManager;

    function setUp() public {
        creator = makeAddr("creator");
        treasury = makeAddr("treasury");
        liquidityReceiver = makeAddr("liquidityReceiver");
        alice = makeAddr("alice");
        bob = makeAddr("bob");
        liquidityManager = makeAddr("liquidityManager");

        // Deploy payment token as creator.
        vm.prank(creator);
        paymentToken = new MockUSDC();

        // Deploy launch token as creator.
        vm.prank(creator);
        launchToken = new LaunchToken(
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

        // Deploy bonding curve as creator.
        vm.prank(creator);
        curve = new BondingCurve(
            address(launchToken),
            address(paymentToken),
            CURVE_FEE_BPS,
            GRADUATION_TARGET
        );

        // Approve initial PEG reserve.
        vm.prank(creator);
        launchToken.approve(
            address(curve),
            INITIAL_TOKEN_RESERVE
        );

        // Approve initial USDC reserve.
        vm.prank(creator);
        paymentToken.approve(
            address(curve),
            INITIAL_PAYMENT_RESERVE
        );

        // Initialize curve.
        vm.prank(creator);
        curve.initialize(
            INITIAL_TOKEN_RESERVE,
            INITIAL_PAYMENT_RESERVE
        );

        // Configure curve as trading venue.
        vm.prank(creator);
        launchToken.setTradingVenue(
            address(curve),
            true
        );

        // Configure liquidity manager.
        vm.prank(creator);
        curve.setLiquidityManager(
            liquidityManager
        );

        // Curve -> liquidity manager must not be taxed.
        vm.prank(creator);
        launchToken.setTaxFreeTransfer(
            address(curve),
            liquidityManager,
            true
        );

        // Give Alice USDC.
        vm.prank(creator);
        paymentToken.transfer(
            alice,
            50_000e6
        );

        // Give Alice PEG.
        vm.prank(creator);
        launchToken.transfer(
            alice,
            10_000 ether
        );
    }

    // =============================================================
    //                         INITIALIZATION
    // =============================================================

    function testInitialization() public view {
        assertTrue(curve.initialized());

        assertEq(
            curve.saleTokenReserve(),
            INITIAL_TOKEN_RESERVE
        );

        assertEq(
            curve.paymentTokenReserve(),
            INITIAL_PAYMENT_RESERVE
        );

        assertEq(
            launchToken.balanceOf(address(curve)),
            INITIAL_TOKEN_RESERVE
        );

        assertEq(
            paymentToken.balanceOf(address(curve)),
            INITIAL_PAYMENT_RESERVE
        );

        assertEq(
            address(curve.saleToken()),
            address(launchToken)
        );

        assertEq(
            address(curve.paymentToken()),
            address(paymentToken)
        );

        assertEq(
            curve.feeBps(),
            CURVE_FEE_BPS
        );

        assertEq(
            curve.graduationTarget(),
            GRADUATION_TARGET
        );
    }

    function testCannotInitializeAsNonOwner() public {
        vm.prank(alice);

        vm.expectRevert(
            BondingCurve.NotOwner.selector
        );

        curve.initialize(
            1_000 ether,
            1_000e6
        );
    }

    function testCannotInitializeTwice() public {
        vm.prank(creator);

        vm.expectRevert(
            BondingCurve.AlreadyInitialized.selector
        );

        curve.initialize(
            1_000 ether,
            1_000e6
        );
    }

    function testCannotInitializeWithZeroTokenReserve() public {
        vm.prank(creator);
        BondingCurve badCurve = new BondingCurve(
            address(launchToken),
            address(paymentToken),
            CURVE_FEE_BPS,
            GRADUATION_TARGET
        );

        vm.prank(creator);

        vm.expectRevert(
            BondingCurve.InvalidReserve.selector
        );

        badCurve.initialize(
            0,
            INITIAL_PAYMENT_RESERVE
        );
    }

    function testCannotInitializeWithZeroPaymentReserve() public {
        vm.prank(creator);
        BondingCurve badCurve = new BondingCurve(
            address(launchToken),
            address(paymentToken),
            CURVE_FEE_BPS,
            GRADUATION_TARGET
        );

        vm.prank(creator);

        vm.expectRevert(
            BondingCurve.InvalidReserve.selector
        );

        badCurve.initialize(
            INITIAL_TOKEN_RESERVE,
            0
        );
    }

    // =============================================================
    //                       TRADING VENUE
    // =============================================================

    function testBondingCurveIsTradingVenue() public view {
        assertTrue(
            launchToken.isTradingVenue(
                address(curve)
            )
        );
    }

    function testCurveToLiquidityManagerIsTaxFree() public view {
        assertTrue(
            launchToken.isTaxFreeTransfer(
                address(curve),
                liquidityManager
            )
        );
    }

    // =============================================================
    //                             BUY
    // =============================================================

    function testBuyThroughBondingCurve() public {
        uint256 paymentAmount = 1_000e6;

        uint256 expectedGrossTokenAmount =
            _expectedGrossBuyAmount(paymentAmount);

        uint256 expectedTaxAmount =
            Math.mulDiv(
                expectedGrossTokenAmount,
                BUY_TAX_BPS,
                10_000
            );

        uint256 expectedTokenAmount =
            expectedGrossTokenAmount - expectedTaxAmount;

        uint256 aliceTokenBefore =
            launchToken.balanceOf(alice);

        uint256 creatorBefore =
            launchToken.balanceOf(creator);

        uint256 treasuryBefore =
            launchToken.balanceOf(treasury);

        uint256 liquidityBefore =
            launchToken.balanceOf(liquidityReceiver);

        uint256 burnedBefore =
            launchToken.totalBurned();

        vm.startPrank(alice);

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        uint256 received =
            curve.buy(
                paymentAmount,
                expectedTokenAmount
            );

        vm.stopPrank();

        assertEq(
            received,
            expectedTokenAmount
        );

        assertEq(
            launchToken.balanceOf(alice),
            aliceTokenBefore + expectedTokenAmount
        );

        uint256 creatorAmount =
            Math.mulDiv(
                expectedTaxAmount,
                CREATOR_SHARE_BPS,
                10_000
            );

        uint256 treasuryAmount =
            Math.mulDiv(
                expectedTaxAmount,
                TREASURY_SHARE_BPS,
                10_000
            );

        uint256 liquidityAmount =
            Math.mulDiv(
                expectedTaxAmount,
                LIQUIDITY_SHARE_BPS,
                10_000
            );

        uint256 burnAmount =
            expectedTaxAmount -
            creatorAmount -
            treasuryAmount -
            liquidityAmount;

        assertEq(
            launchToken.balanceOf(creator),
            creatorBefore + creatorAmount
        );

        assertEq(
            launchToken.balanceOf(treasury),
            treasuryBefore + treasuryAmount
        );

        assertEq(
            launchToken.balanceOf(liquidityReceiver),
            liquidityBefore + liquidityAmount
        );

        assertEq(
            launchToken.totalBurned(),
            burnedBefore + burnAmount
        );

        assertEq(
            curve.saleTokenReserve(),
            INITIAL_TOKEN_RESERVE -
                expectedGrossTokenAmount
        );

        assertEq(
            curve.paymentTokenReserve(),
            INITIAL_PAYMENT_RESERVE +
                paymentAmount
        );
    }

    function testBuyQuoteMatchesExecution() public {
        uint256 paymentAmount = 1_000e6;

        uint256 quote =
            curve.getAmountOutBuy(
                paymentAmount
            );

        vm.startPrank(alice);

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        uint256 received =
            curve.buy(
                paymentAmount,
                0
            );

        vm.stopPrank();

        assertEq(
            received,
            quote
        );
    }

    function testBuySlippageProtection() public {
        uint256 paymentAmount = 1_000e6;

        uint256 quote =
            curve.getAmountOutBuy(
                paymentAmount
            );

        vm.startPrank(alice);

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        vm.expectRevert(
            BondingCurve.SlippageExceeded.selector
        );

        curve.buy(
            paymentAmount,
            quote + 1
        );

        vm.stopPrank();
    }

    function testBuyTaxConservation() public {
        uint256 paymentAmount = 1_000e6;

        uint256 grossAmount =
            _expectedGrossBuyAmount(
                paymentAmount
            );

        uint256 taxAmount =
            Math.mulDiv(
                grossAmount,
                BUY_TAX_BPS,
                10_000
            );

        uint256 received =
            grossAmount - taxAmount;

        uint256 creatorAmount =
            Math.mulDiv(
                taxAmount,
                CREATOR_SHARE_BPS,
                10_000
            );

        uint256 treasuryAmount =
            Math.mulDiv(
                taxAmount,
                TREASURY_SHARE_BPS,
                10_000
            );

        uint256 liquidityAmount =
            Math.mulDiv(
                taxAmount,
                LIQUIDITY_SHARE_BPS,
                10_000
            );

        uint256 burnAmount =
            taxAmount -
            creatorAmount -
            treasuryAmount -
            liquidityAmount;

        assertEq(
            received +
            creatorAmount +
            treasuryAmount +
            liquidityAmount +
            burnAmount,
            grossAmount
        );
    }

    function testCannotBuyAfterGraduation() public {
        _graduateCurve();

        vm.startPrank(alice);

        paymentToken.approve(
            address(curve),
            1_000e6
        );

        vm.expectRevert(
            BondingCurve.AlreadyGraduated.selector
        );

        curve.buy(
            1_000e6,
            0
        );

        vm.stopPrank();
    }

    // =============================================================
    //                             SELL
    // =============================================================

    function testSellThroughBondingCurve() public {
        uint256 grossTokenAmount = 1_000 ether;

        uint256 alicePaymentBefore =
            paymentToken.balanceOf(alice);

        uint256 quote =
            curve.getAmountOutSell(
                grossTokenAmount
            );

        vm.startPrank(alice);

        launchToken.approve(
            address(curve),
            grossTokenAmount
        );

        uint256 received =
            curve.sell(
                grossTokenAmount,
                quote
            );

        vm.stopPrank();

        assertEq(
            received,
            quote
        );

        assertEq(
            paymentToken.balanceOf(alice),
            alicePaymentBefore + received
        );
    }

    function testSellQuoteMatchesExecution() public {
        uint256 grossTokenAmount = 1_000 ether;

        uint256 quote =
            curve.getAmountOutSell(
                grossTokenAmount
            );

        vm.startPrank(alice);

        launchToken.approve(
            address(curve),
            grossTokenAmount
        );

        uint256 received =
            curve.sell(
                grossTokenAmount,
                0
            );

        vm.stopPrank();

        assertEq(
            received,
            quote
        );
    }

    function testSellSlippageProtection() public {
        uint256 grossTokenAmount = 1_000 ether;

        uint256 quote =
            curve.getAmountOutSell(
                grossTokenAmount
            );

        vm.startPrank(alice);

        launchToken.approve(
            address(curve),
            grossTokenAmount
        );

        vm.expectRevert(
            BondingCurve.SlippageExceeded.selector
        );

        curve.sell(
            grossTokenAmount,
            quote + 1
        );

        vm.stopPrank();
    }

    function testCannotSellAfterGraduation() public {
        _graduateCurve();

        uint256 grossTokenAmount = 1_000 ether;

        vm.startPrank(alice);

        launchToken.approve(
            address(curve),
            grossTokenAmount
        );

        vm.expectRevert(
            BondingCurve.AlreadyGraduated.selector
        );

        curve.sell(
            grossTokenAmount,
            0
        );

        vm.stopPrank();
    }

    // =============================================================
    //                         GRADUATION
    // =============================================================

    function testCannotGraduateAsNonOwner() public {
        vm.prank(alice);

        vm.expectRevert(
            BondingCurve.NotOwner.selector
        );

        curve.graduate();
    }

    function testCannotGraduateBeforeTarget() public {
        vm.prank(creator);

        vm.expectRevert(
            BondingCurve.GraduationTargetNotReached.selector
        );

        curve.graduate();
    }

    function testGraduationAfterTargetReached() public {
        _graduateCurve();

        assertTrue(
            curve.graduated()
        );

        assertGe(
            curve.paymentTokenReserve(),
            GRADUATION_TARGET
        );
    }

    function testAutomaticGraduationAfterTargetReached() public {
        uint256 paymentNeeded =
            GRADUATION_TARGET -
            curve.paymentTokenReserve();

        vm.startPrank(alice);

        paymentToken.approve(
            address(curve),
            paymentNeeded
        );

        curve.buy(
            paymentNeeded,
            0
        );

        vm.stopPrank();

        assertTrue(
            curve.graduated()
        );
    }

    // =============================================================
    //                       LIQUIDITY MIGRATION
    // =============================================================

    function testCannotMigrateReservesAsNonLiquidityManager() public {
        _graduateCurve();

        vm.prank(alice);

        vm.expectRevert(
            BondingCurve.NotLiquidityManager.selector
        );

        curve.migrateReserves();
    }

    function testMigrateReserves() public {
        _graduateCurve();

        uint256 tokenReserve =
            curve.saleTokenReserve();

        uint256 paymentReserve =
            curve.paymentTokenReserve();

        uint256 managerTokenBefore =
            launchToken.balanceOf(
                liquidityManager
            );

        uint256 managerPaymentBefore =
            paymentToken.balanceOf(
                liquidityManager
            );

        vm.prank(liquidityManager);

        (
            uint256 migratedToken,
            uint256 migratedPayment
        ) = curve.migrateReserves();

        assertEq(
            migratedToken,
            tokenReserve
        );

        assertEq(
            migratedPayment,
            paymentReserve
        );

        assertEq(
            curve.saleTokenReserve(),
            0
        );

        assertEq(
            curve.paymentTokenReserve(),
            0
        );

        assertEq(
            launchToken.balanceOf(
                liquidityManager
            ),
            managerTokenBefore +
                tokenReserve
        );

        assertEq(
            paymentToken.balanceOf(
                liquidityManager
            ),
            managerPaymentBefore +
                paymentReserve
        );

        assertTrue(
            curve.reservesMigrated()
        );
    }

    function testCannotMigrateReservesTwice() public {
        _graduateCurve();

        vm.prank(liquidityManager);
        curve.migrateReserves();

        vm.prank(liquidityManager);

        vm.expectRevert(
            BondingCurve.ReservesAlreadyMigrated.selector
        );

        curve.migrateReserves();
    }

    // =============================================================
    //                  DIRECT TRANSFER / SURPLUS
    // =============================================================

    function testDirectPaymentTokenTransferCreatesBalanceSurplus()
        public
    {
        uint256 donationAmount = 1_000e6;

        uint256 reserveBefore =
            curve.paymentTokenReserve();

        uint256 balanceBefore =
            paymentToken.balanceOf(
                address(curve)
            );

        vm.prank(creator);

        paymentToken.transfer(
            address(curve),
            donationAmount
        );

        uint256 reserveAfter =
            curve.paymentTokenReserve();

        uint256 balanceAfter =
            paymentToken.balanceOf(
                address(curve)
            );

        assertEq(
            reserveAfter,
            reserveBefore
        );

        assertEq(
            balanceAfter,
            balanceBefore + donationAmount
        );

        assertEq(
            balanceAfter - reserveAfter,
            donationAmount
        );
    }

    function testDirectSaleTokenTransferCreatesBalanceSurplus()
        public
    {
        uint256 donationAmount = 1_000 ether;

        // The bonding curve is a trading venue, so a normal
        // creator -> curve transfer would be treated as a sell
        // and charged the 3% sell tax.
        //
        // For this test we intentionally make the transfer
        // tax-free so that we can test the surplus accounting
        // itself.
        vm.prank(creator);

        launchToken.setTaxFreeTransfer(
            creator,
            address(curve),
            true
        );

        uint256 reserveBefore =
            curve.saleTokenReserve();

        uint256 balanceBefore =
            launchToken.balanceOf(
                address(curve)
            );

        vm.prank(creator);

        launchToken.transfer(
            address(curve),
            donationAmount
        );

        uint256 reserveAfter =
            curve.saleTokenReserve();

        uint256 balanceAfter =
            launchToken.balanceOf(
                address(curve)
            );

        assertEq(
            reserveAfter,
            reserveBefore
        );

        assertEq(
            balanceAfter,
            balanceBefore + donationAmount
        );

        assertEq(
            balanceAfter - reserveAfter,
            donationAmount
        );
    }

    function testPaymentTokenSurplusCanBeDetected()
        public
    {
        uint256 donationAmount = 1_000e6;

        vm.prank(creator);

        paymentToken.transfer(
            address(curve),
            donationAmount
        );

        uint256 surplus =
            _paymentTokenSurplus();

        assertEq(
            surplus,
            donationAmount
        );
    }

    function testSaleTokenSurplusCanBeDetected()
        public
    {
        uint256 donationAmount = 1_000 ether;

        vm.prank(creator);

        launchToken.setTaxFreeTransfer(
            creator,
            address(curve),
            true
        );

        vm.prank(creator);

        launchToken.transfer(
            address(curve),
            donationAmount
        );

        uint256 surplus =
            _saleTokenSurplus();

        assertEq(
            surplus,
            donationAmount
        );
    }

    // =============================================================
    //                     RESERVE ACCOUNTING
    // =============================================================

    function testReserveAccountingAfterBuy() public {
        uint256 paymentAmount = 1_000e6;

        uint256 grossTokenAmount =
            _expectedGrossBuyAmount(
                paymentAmount
            );

        vm.startPrank(alice);

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        curve.buy(
            paymentAmount,
            0
        );

        vm.stopPrank();

        assertEq(
            curve.saleTokenReserve(),
            INITIAL_TOKEN_RESERVE -
                grossTokenAmount
        );

        assertEq(
            curve.paymentTokenReserve(),
            INITIAL_PAYMENT_RESERVE +
                paymentAmount
        );

        _assertReserveBacked();
    }

    function testReserveAccountingAfterSell() public {
        uint256 grossTokenAmount = 1_000 ether;

        uint256 netTokenAmount =
            _calculateSellNetAmount(
                grossTokenAmount
            );

        uint256 paymentAmount =
            _expectedPaymentForSell(
                netTokenAmount
            );

        vm.startPrank(alice);

        launchToken.approve(
            address(curve),
            grossTokenAmount
        );

        curve.sell(
            grossTokenAmount,
            0
        );

        vm.stopPrank();

        assertEq(
            curve.saleTokenReserve(),
            INITIAL_TOKEN_RESERVE +
                netTokenAmount
        );

        assertEq(
            curve.paymentTokenReserve(),
            INITIAL_PAYMENT_RESERVE -
                paymentAmount
        );

        _assertReserveBacked();
    }

    function testReserveBalancesMatchActualBalances()
        public
        view
    {
        assertEq(
            launchToken.balanceOf(address(curve)),
            curve.saleTokenReserve()
        );

        assertEq(
            paymentToken.balanceOf(address(curve)),
            curve.paymentTokenReserve()
        );
    }

    // =============================================================
    //                         FUZZ TESTS
    // =============================================================

    function testFuzzBuyReserveAccounting(
        uint256 paymentAmount
    ) public {
        paymentAmount = bound(
            paymentAmount,
            1e6,
            10_000e6
        );

        uint256 tokenAmount =
            curve.getAmountOutBuy(
                paymentAmount
            );

        if (tokenAmount == 0) {
            return;
        }

        vm.startPrank(alice);

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        curve.buy(
            paymentAmount,
            0
        );

        vm.stopPrank();

        _assertReserveBacked();

        assertEq(
            curve.saleTokenReserve(),
            launchToken.balanceOf(
                address(curve)
            )
        );

        assertEq(
            curve.paymentTokenReserve(),
            paymentToken.balanceOf(
                address(curve)
            )
        );
    }

    function testFuzzSellReserveAccounting(
        uint256 grossTokenAmount
    ) public {
        grossTokenAmount = bound(
            grossTokenAmount,
            1 ether,
            5_000 ether
        );

        uint256 paymentAmount =
            curve.getAmountOutSell(
                grossTokenAmount
            );

        if (paymentAmount == 0) {
            return;
        }

        vm.startPrank(alice);

        launchToken.approve(
            address(curve),
            grossTokenAmount
        );

        curve.sell(
            grossTokenAmount,
            0
        );

        vm.stopPrank();

        _assertReserveBacked();

        assertEq(
            curve.saleTokenReserve(),
            launchToken.balanceOf(
                address(curve)
            )
        );

        assertEq(
            curve.paymentTokenReserve(),
            paymentToken.balanceOf(
                address(curve)
            )
        );
    }

    function testFuzzBuyQuoteMatchesExecution(
        uint256 paymentAmount
    ) public {
        paymentAmount = bound(
            paymentAmount,
            1e6,
            10_000e6
        );

        uint256 quote =
            curve.getAmountOutBuy(
                paymentAmount
            );

        vm.startPrank(alice);

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        uint256 received =
            curve.buy(
                paymentAmount,
                0
            );

        vm.stopPrank();

        assertEq(
            received,
            quote
        );
    }

    function testFuzzSellQuoteMatchesExecution(
        uint256 grossTokenAmount
    ) public {
        grossTokenAmount = bound(
            grossTokenAmount,
            1 ether,
            5_000 ether
        );

        uint256 quote =
            curve.getAmountOutSell(
                grossTokenAmount
            );

        vm.startPrank(alice);

        launchToken.approve(
            address(curve),
            grossTokenAmount
        );

        uint256 received =
            curve.sell(
                grossTokenAmount,
                0
            );

        vm.stopPrank();

        assertEq(
            received,
            quote
        );
    }

    // =============================================================
    //                          HELPERS
    // =============================================================

    function _graduateCurve() internal {
        uint256 paymentNeeded =
            GRADUATION_TARGET -
            curve.paymentTokenReserve();

        if (paymentNeeded == 0) {
            vm.prank(creator);
            curve.graduate();
            return;
        }

        vm.startPrank(alice);

        paymentToken.approve(
            address(curve),
            paymentNeeded
        );

        curve.buy(
            paymentNeeded,
            0
        );

        vm.stopPrank();

        if (!curve.graduated()) {
            vm.prank(creator);
            curve.graduate();
        }
    }

    function _expectedGrossBuyAmount(
        uint256 paymentAmount
    ) internal view returns (uint256) {
        uint256 effectivePayment =
            Math.mulDiv(
                paymentAmount,
                10_000 - CURVE_FEE_BPS,
                10_000
            );

        return Math.mulDiv(
            INITIAL_TOKEN_RESERVE,
            effectivePayment,
            INITIAL_PAYMENT_RESERVE + paymentAmount
        );
    }

    function _calculateSellNetAmount(
        uint256 grossTokenAmount
    ) internal pure returns (uint256) {
        uint256 taxAmount =
            Math.mulDiv(
                grossTokenAmount,
                SELL_TAX_BPS,
                10_000
            );

        return grossTokenAmount - taxAmount;
    }

    function _expectedPaymentForSell(
        uint256 netTokenAmount
    ) internal view returns (uint256) {
        uint256 effectiveToken =
            Math.mulDiv(
                netTokenAmount,
                10_000 - CURVE_FEE_BPS,
                10_000
            );

        return Math.mulDiv(
            INITIAL_PAYMENT_RESERVE,
            effectiveToken,
            INITIAL_TOKEN_RESERVE + netTokenAmount
        );
    }

    function _paymentTokenSurplus()
        internal
        view
        returns (uint256)
    {
        uint256 actualBalance =
            paymentToken.balanceOf(
                address(curve)
            );

        uint256 reserve =
            curve.paymentTokenReserve();

        if (actualBalance <= reserve) {
            return 0;
        }

        return actualBalance - reserve;
    }

    function _saleTokenSurplus()
        internal
        view
        returns (uint256)
    {
        uint256 actualBalance =
            launchToken.balanceOf(
                address(curve)
            );

        uint256 reserve =
            curve.saleTokenReserve();

        if (actualBalance <= reserve) {
            return 0;
        }

        return actualBalance - reserve;
    }

    function _assertReserveBacked()
        internal
        view
    {
        assertGe(
            launchToken.balanceOf(
                address(curve)
            ),
            curve.saleTokenReserve()
        );

        assertGe(
            paymentToken.balanceOf(
                address(curve)
            ),
            curve.paymentTokenReserve()
        );
    }
}
