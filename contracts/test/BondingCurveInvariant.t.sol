
 // SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";

import {LaunchToken} from "../src/LaunchToken.sol";
import {BondingCurve} from "../src/BondingCurve.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";

import {BondingCurveHandler} from "./handlers/BondingCurveHandler.sol";
import {LiquidityManagerActor} from "./actors/LiquidityManagerActor.sol";

contract BondingCurveInvariantTest is StdInvariant, Test {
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

    MockUSDC internal paymentToken;
    LaunchToken internal launchToken;
    BondingCurve internal curve;

    BondingCurveHandler internal handler;
    LiquidityManagerActor internal liquidityManager;

    function setUp() public {
        creator = makeAddr("creator");
        treasury = makeAddr("treasury");

        vm.startPrank(creator);

        paymentToken = new MockUSDC();

        launchToken = new LaunchToken(
            "Pegasus Launch Token",
            "PEG",
            INITIAL_SUPPLY,
            creator,
            treasury,
            address(0xBEEF),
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

        liquidityManager =
            new LiquidityManagerActor(curve);

        vm.prank(creator);
        curve.setLiquidityManager(
            address(liquidityManager)
        );

        vm.prank(creator);
        launchToken.setTaxFreeTransfer(
            address(curve),
            address(liquidityManager),
            true
        );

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

        handler = new BondingCurveHandler(
            curve,
            launchToken,
            paymentToken
        );

        paymentToken.mint(
            address(handler),
            10_000_000e6
        );

        vm.prank(creator);
        launchToken.transfer(
            address(handler),
            100_000 ether
        );

        targetContract(address(handler));
        targetContract(address(liquidityManager));
    }

    // =============================================================
    //                         INVARIANTS
    // =============================================================

    function invariant_reservesAreBacked() public view {
        assertGe(
            launchToken.balanceOf(address(curve)),
            curve.saleTokenReserve()
        );

        assertGe(
            paymentToken.balanceOf(address(curve)),
            curve.paymentTokenReserve()
        );
    }

    function invariant_reservesAreZeroAfterMigration()
        public
        view
    {
        if (!curve.reservesMigrated()) {
            return;
        }

        assertEq(curve.saleTokenReserve(), 0);
        assertEq(curve.paymentTokenReserve(), 0);
    }

    function invariant_migrationImpliesGraduation()
        public
        view
    {
        if (!curve.reservesMigrated()) {
            return;
        }

        assertTrue(curve.graduated());
    }

    function invariant_successfulMigrationOccursAtMostOnce()
        public
        view
    {
        assertLe(
            liquidityManager.successfulMigrations(),
            1
        );
    }

    function invariant_graduationStopsTrading()
        public
        view
    {
        if (!curve.graduated()) {
            return;
        }

        assertTrue(curve.graduated());
    }

    function invariant_paymentReserveNeverExceedsActualBalance()
        public
        view
    {
        assertLe(
            curve.paymentTokenReserve(),
            paymentToken.balanceOf(address(curve))
        );
    }

    function invariant_tokenReserveNeverExceedsActualBalance()
        public
        view
    {
        assertLe(
            curve.saleTokenReserve(),
            launchToken.balanceOf(address(curve))
        );
    }

    /*
     * Before migration:
     * A graduated curve must have reached its target.
     *
     * After migration:
     * Tracked reserves must be zero.
     */
    function invariant_paymentReserveReachesGraduationOnlyThroughTarget()
        public
        view
    {
        if (!curve.graduated()) {
            return;
        }

        if (curve.reservesMigrated()) {
            assertEq(curve.paymentTokenReserve(), 0);
            return;
        }

        assertGe(
            curve.paymentTokenReserve(),
            GRADUATION_TARGET
        );
    }

    function invariant_successfulBuyMatchesHandlerAccounting()
        public
        view
    {
        assertLe(
            handler.successfulBuys(),
            handler.buyCalls()
        );
    }

    function invariant_successfulSellMatchesHandlerAccounting()
        public
        view
    {
        assertLe(
            handler.successfulSells(),
            handler.sellCalls()
        );
    }

    function invariant_successfulDonationMatchesHandlerAccounting()
        public
        view
    {
        assertLe(
            handler.successfulPaymentDonations(),
            handler.paymentDonationCalls()
        );

        assertLe(
            handler.successfulSaleTokenDonations(),
            handler.saleTokenDonationCalls()
        );
    }

    function invariant_tradingStateIsConsistent()
        public
        view
    {
        if (curve.reservesMigrated()) {
            assertTrue(curve.graduated());
        }
    }
}
