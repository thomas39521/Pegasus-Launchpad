// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {LaunchToken} from "../src/LaunchToken.sol";
import {BondingCurve} from "../src/BondingCurve.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";

contract BondingCurveLifecycleTest is Test {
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
    address internal buyer;

    MockUSDC internal paymentToken;
    LaunchToken internal launchToken;
    BondingCurve internal curve;

    function setUp() public {
        creator = makeAddr("creator");
        treasury = makeAddr("treasury");
        liquidityReceiver = makeAddr("liquidityReceiver");
        buyer = makeAddr("buyer");

        /*
         * Deploy token and bonding curve as the creator.
         */
        vm.startPrank(creator);

        paymentToken = new MockUSDC();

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

        curve = new BondingCurve(
            address(launchToken),
            address(paymentToken),
            CURVE_FEE_BPS,
            GRADUATION_TARGET
        );

        /*
         * The bonding curve is a trading venue.
         *
         * Therefore:
         *
         * curve -> buyer
         *     = buy tax
         *
         * buyer -> curve
         *     = sell tax
         */
        launchToken.setTradingVenue(
            address(curve),
            true
        );

        /*
         * Initial creator -> curve liquidity must
         * not be taxed.
         */
        launchToken.setTaxFreeTransfer(
            creator,
            address(curve),
            true
        );

        vm.stopPrank();

        /*
         * Approve and initialize the curve.
         */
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

        /*
         * Fund the buyer.
         */
        paymentToken.mint(
            buyer,
            100_000e6
        );
    }

    // =============================================================
    //                         INITIAL STATE
    // =============================================================

    function testInitialState() public view {
        assertTrue(
            curve.initialized()
        );

        assertFalse(
            curve.graduated()
        );

        assertFalse(
            curve.reservesMigrated()
        );

        assertEq(
            curve.saleTokenReserve(),
            INITIAL_TOKEN_RESERVE
        );

        assertEq(
            curve.paymentTokenReserve(),
            INITIAL_PAYMENT_RESERVE
        );

        /*
         * Verify that the curve is actually registered
         * as a trading venue.
         */
        assertTrue(
            launchToken.isTradingVenue(
                address(curve)
            )
        );

        /*
         * Verify that initialization was tax-free.
         */
        assertEq(
            launchToken.balanceOf(
                address(curve)
            ),
            INITIAL_TOKEN_RESERVE
        );
    }

    // =============================================================
    //                            BUY
    // =============================================================

    function testBuyIncreasesPaymentReserve()
        public
    {
        uint256 paymentAmount =
            1_000e6;

        uint256 previousPaymentReserve =
            curve.paymentTokenReserve();

        uint256 expectedTokenReceived =
            curve.getAmountOutBuy(
                paymentAmount
            );

        vm.startPrank(buyer);

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        uint256 actualTokenReceived =
            curve.buy(
                paymentAmount,
                0
            );

        vm.stopPrank();

        assertGt(
            actualTokenReceived,
            0
        );

        assertEq(
            actualTokenReceived,
            expectedTokenReceived
        );

        /*
         * The full payment amount enters the curve.
         */
        assertEq(
            curve.paymentTokenReserve(),
            previousPaymentReserve +
            paymentAmount
        );

        /*
         * The buyer receives the amount after
         * LaunchToken's buy tax.
         */
        assertEq(
            launchToken.balanceOf(buyer),
            actualTokenReceived
        );
    }

    // =============================================================
    //                     GRADUATION
    // =============================================================

    function testCannotBuyAfterGraduation()
        public
    {
        _graduateCurve();

        vm.startPrank(buyer);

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

    function testCannotSellAfterGraduation()
        public
    {
        _graduateCurve();

        /*
         * Give the buyer some PEG.
         */
        vm.startPrank(creator);

        /*
         * Creator -> buyer is not a trading-venue
         * interaction, so no tax is charged.
         */
        launchToken.transfer(
            buyer,
            10_000 ether
        );

        vm.stopPrank();

        vm.startPrank(buyer);

        launchToken.approve(
            address(curve),
            10_000 ether
        );

        vm.expectRevert(
            BondingCurve.AlreadyGraduated.selector
        );

        curve.sell(
            10_000 ether,
            0
        );

        vm.stopPrank();
    }

    // =============================================================
    //                         MIGRATION
    // =============================================================

    function testCannotMigrateBeforeGraduation()
        public
    {
        address liquidityManager =
            makeAddr("liquidityManager");

        vm.prank(creator);

        curve.setLiquidityManager(
            liquidityManager
        );

        /*
         * Migration itself must be tax-free.
         */
        vm.prank(creator);

        launchToken.setTaxFreeTransfer(
            address(curve),
            liquidityManager,
            true
        );

        vm.prank(liquidityManager);

        vm.expectRevert(
            BondingCurve.GraduationRequired.selector
        );

        curve.migrateReserves();
    }

    function testMigrationZeroesTrackedReserves()
        public
    {
        address liquidityManager =
            makeAddr("liquidityManager");

        vm.prank(creator);

        curve.setLiquidityManager(
            liquidityManager
        );

        /*
         * Migration must not pay token tax.
         */
        vm.prank(creator);

        launchToken.setTaxFreeTransfer(
            address(curve),
            liquidityManager,
            true
        );

        _graduateCurve();

        uint256 expectedTokenReserve =
            curve.saleTokenReserve();

        uint256 expectedPaymentReserve =
            curve.paymentTokenReserve();

        uint256 managerTokenBalanceBefore =
            launchToken.balanceOf(
                liquidityManager
            );

        uint256 managerPaymentBalanceBefore =
            paymentToken.balanceOf(
                liquidityManager
            );

        vm.prank(liquidityManager);

        (
            uint256 migratedTokenAmount,
            uint256 migratedPaymentAmount
        ) = curve.migrateReserves();

        assertEq(
            migratedTokenAmount,
            expectedTokenReserve
        );

        assertEq(
            migratedPaymentAmount,
            expectedPaymentReserve
        );

        assertTrue(
            curve.reservesMigrated()
        );

        assertEq(
            curve.saleTokenReserve(),
            0
        );

        assertEq(
            curve.paymentTokenReserve(),
            0
        );

        /*
         * The liquidity manager receives the complete
         * reserve amounts.
         */
        assertEq(
            launchToken.balanceOf(
                liquidityManager
            ),
            managerTokenBalanceBefore +
            expectedTokenReserve
        );

        assertEq(
            paymentToken.balanceOf(
                liquidityManager
            ),
            managerPaymentBalanceBefore +
            expectedPaymentReserve
        );
    }

    function testCannotMigrateTwice()
        public
    {
        address liquidityManager =
            makeAddr("liquidityManager");

        vm.prank(creator);

        curve.setLiquidityManager(
            liquidityManager
        );

        vm.prank(creator);

        launchToken.setTaxFreeTransfer(
            address(curve),
            liquidityManager,
            true
        );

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
    //                    AUTO-GRADUATION
    // =============================================================

    function testGraduationIsTriggeredByPaymentReserve()
        public
    {
        uint256 paymentAmount =
            GRADUATION_TARGET -
            INITIAL_PAYMENT_RESERVE +
            1e6;

        vm.startPrank(buyer);

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        curve.buy(
            paymentAmount,
            0
        );

        vm.stopPrank();

        assertTrue(
            curve.graduated()
        );

        assertGe(
            curve.paymentTokenReserve(),
            GRADUATION_TARGET
        );
    }

    // =============================================================
    //                           HELPERS
    // =============================================================

    function _graduateCurve()
        internal
    {
        uint256 paymentAmount =
            GRADUATION_TARGET -
            INITIAL_PAYMENT_RESERVE +
            1e6;

        vm.startPrank(buyer);

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        curve.buy(
            paymentAmount,
            0
        );

        vm.stopPrank();

        assertTrue(
            curve.graduated()
        );
    }
}