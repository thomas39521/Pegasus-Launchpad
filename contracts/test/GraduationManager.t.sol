// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {MockUSDC} from "../src/mocks/MockUSDC.sol";
import {LaunchToken} from "../src/LaunchToken.sol";
import {BondingCurve} from "../src/BondingCurve.sol";
import {GraduationManager} from "../src/GraduationManager.sol";

contract GraduationManagerTest is Test {

    MockUSDC usdc;

    LaunchToken token;

    BondingCurve curve;

    GraduationManager manager;


    uint256 constant TOKEN_RESERVE =
        1_000_000 ether;

    uint256 constant PAYMENT_RESERVE =
        100_000 * 10 ** 6;

    uint256 constant FEE_BPS =
        30;

    uint256 constant GRADUATION_TARGET =
        200_000 * 10 ** 6;


    address alice;


    function setUp()
        public
    {
        // --------------------------------------------------------
        // Tokens
        // --------------------------------------------------------

        usdc =
            new MockUSDC();

        token = new LaunchToken(
            "Example Token",
            "EXM",
            100_000_000 ether,
            address(this), // creator_
            address(this), // treasury_
            address(this), // liquidityReceiver_
            address(this), // factory_
            200,            // buyTaxBps_
            300,            // sellTaxBps_
            5_000,          // creatorShareBps_
            2_000,          // treasuryShareBps_
            2_000,          // liquidityShareBps_
            1_000           // burnShareBps_
        );


        // --------------------------------------------------------
        // User
        // --------------------------------------------------------

        alice =
            makeAddr("alice");


        usdc.mint(
            alice,
            200_000 * 10 ** 6
        );


        // --------------------------------------------------------
        // Bonding curve
        // --------------------------------------------------------

        curve =
            new BondingCurve(
                address(token),
                address(usdc),
                FEE_BPS,
                GRADUATION_TARGET
            );


        // --------------------------------------------------------
        // Initial liquidity
        // --------------------------------------------------------

        token.approve(
            address(curve),
            TOKEN_RESERVE
        );

        usdc.approve(
            address(curve),
            PAYMENT_RESERVE
        );

        curve.initialize(
            TOKEN_RESERVE,
            PAYMENT_RESERVE
        );


        // --------------------------------------------------------
        // Graduation manager
        // --------------------------------------------------------

        manager =
            new GraduationManager(
                address(curve)
            );
    }


    // ============================================================
    // CONFIGURATION
    // ============================================================

    function testConfiguration()
        public
        view
    {
        assertEq(
            address(manager.bondingCurve()),
            address(curve)
        );

        assertEq(
            address(manager.saleToken()),
            address(token)
        );

        assertEq(
            address(manager.paymentToken()),
            address(usdc)
        );

        assertEq(
            manager.owner(),
            address(this)
        );
    }


    // ============================================================
    // CANNOT FINALIZE EARLY
    // ============================================================

    function testCannotFinalizeBeforeGraduation()
        public
    {
        vm.expectRevert(
            GraduationManager
                .CurveNotGraduated
                .selector
        );

        manager.finalizeGraduation();
    }


    // ============================================================
    // GRADUATE CURVE
    // ============================================================

    function testTriggerGraduation()
        public
    {
        /*
            Add enough USDC to reach the
            graduation target.
        */

        uint256 amount =
            100_000 * 10 ** 6;


        usdc.mint(
            alice,
            amount
        );


        uint256 output =
            curve.getAmountOutBuy(
                amount
            );


        vm.startPrank(alice);

        usdc.approve(
            address(curve),
            amount
        );

        curve.buy(
            amount,
            output
        );

        vm.stopPrank();


        assertTrue(
            curve.graduated()
        );
    }


    // ============================================================
    // FINALIZE
    // ============================================================

    function testFinalizeGraduation()
        public
    {
        _graduateCurve();


        manager.finalizeGraduation();


        assertTrue(
            manager.finalized()
        );


        assertEq(
            manager.finalSaleTokenReserve(),
            curve.saleTokenReserve()
        );


        assertEq(
            manager.finalPaymentTokenReserve(),
            curve.paymentTokenReserve()
        );
    }


    // ============================================================
    // CANNOT FINALIZE TWICE
    // ============================================================

    function testCannotFinalizeTwice()
        public
    {
        _graduateCurve();


        manager.finalizeGraduation();


        vm.expectRevert(
            GraduationManager
                .AlreadyFinalized
                .selector
        );


        manager.finalizeGraduation();
    }


    // ============================================================
    // LIQUIDITY INFORMATION
    // ============================================================

    function testLiquidityAmounts()
        public
    {
        _graduateCurve();


        manager.finalizeGraduation();


        assertEq(
            manager.liquidityTokenAmount(),
            curve.saleTokenReserve()
        );


        assertEq(
            manager.liquidityPaymentAmount(),
            curve.paymentTokenReserve()
        );
    }


    // ============================================================
    // HELPER
    // ============================================================

    function _graduateCurve()
        internal
    {
        uint256 amount =
            100_000 * 10 ** 6;


        usdc.mint(
            alice,
            amount
        );


        uint256 output =
            curve.getAmountOutBuy(
                amount
            );


        vm.startPrank(alice);

        usdc.approve(
            address(curve),
            amount
        );

        curve.buy(
            amount,
            output
        );

        vm.stopPrank();


        assertTrue(
            curve.graduated()
        );
    }
}