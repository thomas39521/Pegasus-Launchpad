
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

import {MockUSDC} from "../src/mocks/MockUSDC.sol";
import {LaunchToken} from "../src/LaunchToken.sol";
import {BondingCurve} from "../src/BondingCurve.sol";
import {LiquidityManager} from "../src/LiquidityManager.sol";
import {MockV2Factory} from "../src/mocks/MockV2Factory.sol";
import {MockV2Router} from "../src/mocks/MockV2Router.sol";
import {LPTokenLocker} from "../src/LPTokenLocker.sol";

contract BondingCurveSecurityTest is Test {
    uint256 internal constant BPS = 10_000;

    uint256 internal constant INITIAL_TOKEN_SUPPLY = 1_000_000 ether;
    uint256 internal constant INITIAL_PAYMENT_LIQUIDITY = 100_000e6;
    uint256 internal constant GRADUATION_TARGET = 200_000e6;

    uint256 internal constant CURVE_FEE_BPS = 100;
    uint256 internal constant BUY_TAX_BPS = 300;
    uint256 internal constant SELL_TAX_BPS = 500;

    address internal creator = address(0x1001);
    address internal treasury = address(0x1002);
    address internal liquidityReceiver = address(0x1003);
    address internal buyer = address(0x1004);
    address internal seller = address(0x1005);
    address internal attacker = address(0x1006);

    MockUSDC internal paymentToken;
    LaunchToken internal saleToken;
    BondingCurve internal curve;
    LiquidityManager internal liquidityManager;
    MockV2Factory internal dexFactory;
    MockV2Router internal router;
    LPTokenLocker internal lpLocker;

    function setUp() public {
        paymentToken = new MockUSDC();

        liquidityManager = new LiquidityManager();

        dexFactory = new MockV2Factory();
        router = new MockV2Router(address(dexFactory), address(0));
        dexFactory.setRouter(address(router));
        lpLocker = new LPTokenLocker();

        liquidityManager.configureDex(
            address(router),
            address(dexFactory),
            address(lpLocker),
            100, // 1% slippage tolerance
            30 days,
            address(0xBEEF),
            false // lock LP tokens
        );

        saleToken = new LaunchToken(
            "Pegasus Project",
            "PEG",
            INITIAL_TOKEN_SUPPLY,
            creator,
            treasury,
            liquidityReceiver,
            address(this),
            BUY_TAX_BPS,
            SELL_TAX_BPS,
            4_000,
            3_000,
            2_000,
            1_000
        );

        curve = new BondingCurve(
            address(saleToken),
            address(paymentToken),
            CURVE_FEE_BPS,
            GRADUATION_TARGET
        );

        // Configure the LiquidityManager on both contracts.
        curve.setLiquidityManager(address(liquidityManager));
        saleToken.setLiquidityManager(address(liquidityManager));
        saleToken.setGraduationController(address(curve));
        
        // Configure the bonding curve as the initial trading venue.
        saleToken.setTradingVenue(address(curve), true);
        
        // Initial creator -> test contract -> curve funding is tax-free.
        saleToken.setTaxFreeTransfer(
            creator,
            address(this),
            true
        );

        saleToken.setTaxFreeTransfer(
            address(this),
            address(curve),
            true
        );

        // Curve -> liquidity manager migration is tax-free.
        saleToken.setTaxFreeTransfer(
            address(curve),
            address(liquidityManager),
            true
        );

        saleToken.disableFactoryConfiguration();

        vm.prank(creator);
        saleToken.transfer(
            address(this),
            INITIAL_TOKEN_SUPPLY
        );

        paymentToken.mint(
            address(this),
            INITIAL_PAYMENT_LIQUIDITY
        );

        saleToken.approve(
            address(curve),
            INITIAL_TOKEN_SUPPLY
        );

        paymentToken.approve(
            address(curve),
            INITIAL_PAYMENT_LIQUIDITY
        );

        curve.initialize(
            INITIAL_TOKEN_SUPPLY,
            INITIAL_PAYMENT_LIQUIDITY
        );

        liquidityManager.approveCurve(address(curve));

        paymentToken.mint(buyer, 100_000e6);
        paymentToken.mint(seller, 100_000e6);
    }

    function testInitialReservesAreCorrect() public view {
        assertEq(
            curve.saleTokenReserve(),
            INITIAL_TOKEN_SUPPLY
        );

        assertEq(
            curve.paymentTokenReserve(),
            INITIAL_PAYMENT_LIQUIDITY
        );

        assertTrue(curve.initialized());
        assertFalse(curve.graduated());
    }

    function testBuyTokens() public {
        uint256 paymentAmount = 1_000e6;

        vm.startPrank(buyer);

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        uint256 expectedOutput =
            curve.getAmountOutBuy(paymentAmount);

        uint256 buyerBalanceBefore =
            saleToken.balanceOf(buyer);

        uint256 received = curve.buy(
            paymentAmount,
            expectedOutput
        );

        vm.stopPrank();

        assertEq(received, expectedOutput);

        assertEq(
            saleToken.balanceOf(buyer) - buyerBalanceBefore,
            received
        );

        assertEq(
            curve.paymentTokenReserve(),
            INITIAL_PAYMENT_LIQUIDITY + paymentAmount
        );
    }

    function testBuyRevertsWhenSlippageExceeded() public {
        vm.startPrank(buyer);

        paymentToken.approve(
            address(curve),
            1_000e6
        );

        vm.expectRevert(
            BondingCurve.SlippageExceeded.selector
        );

        curve.buy(
            1_000e6,
            type(uint256).max
        );

        vm.stopPrank();
    }

    function testBuyRevertsWhenPaymentIsZero() public {
        vm.prank(buyer);

        vm.expectRevert(
            BondingCurve.AmountZero.selector
        );

        curve.buy(0, 0);
    }

    function testSellTokens() public {
        uint256 paymentAmount = 1_000e6;

        vm.startPrank(buyer);

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        curve.buy(paymentAmount, 0);

        vm.stopPrank();

        uint256 grossTokenAmount =
            saleToken.balanceOf(buyer) / 2;

        vm.startPrank(buyer);

        saleToken.approve(
            address(curve),
            grossTokenAmount
        );

        uint256 expectedPayment =
            curve.getAmountOutSell(grossTokenAmount);

        uint256 paymentBefore =
            paymentToken.balanceOf(buyer);

        uint256 received = curve.sell(
            grossTokenAmount,
            expectedPayment
        );

        vm.stopPrank();

        assertEq(received, expectedPayment);

        assertEq(
            paymentToken.balanceOf(buyer) - paymentBefore,
            received
        );
    }

    function testSellRevertsWhenSlippageExceeded() public {
        uint256 paymentAmount = 1_000e6;

        vm.startPrank(buyer);

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        curve.buy(paymentAmount, 0);

        uint256 sellAmount =
            saleToken.balanceOf(buyer) / 2;

        saleToken.approve(
            address(curve),
            sellAmount
        );

        vm.expectRevert(
            BondingCurve.SlippageExceeded.selector
        );

        curve.sell(
            sellAmount,
            type(uint256).max
        );

        vm.stopPrank();
    }

    function testBuyTaxIsApplied() public {
        uint256 paymentAmount = 1_000e6;

        // Calculate the gross token output before buy tax.
        uint256 effectivePayment = Math.mulDiv(
            paymentAmount,
            BPS - CURVE_FEE_BPS,
            BPS
        );

        uint256 grossOutput = Math.mulDiv(
            INITIAL_TOKEN_SUPPLY,
            effectivePayment,
            INITIAL_PAYMENT_LIQUIDITY + paymentAmount
        );

        uint256 expectedTax = Math.mulDiv(
            grossOutput,
            BUY_TAX_BPS,
            BPS
        );

        uint256 expectedReceived =
            grossOutput - expectedTax;

        vm.startPrank(buyer);

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        uint256 quotedOutput =
            curve.getAmountOutBuy(paymentAmount);

        assertEq(
            quotedOutput,
            expectedReceived
        );

        uint256 received =
            curve.buy(paymentAmount, expectedReceived);

        vm.stopPrank();

        assertEq(received, expectedReceived);

        assertEq(
            saleToken.totalBuyTaxCollected(),
            expectedTax
        );
    }

    function testSellTaxIsApplied() public {
        uint256 paymentAmount = 1_000e6;

        vm.startPrank(buyer);

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        curve.buy(paymentAmount, 0);

        uint256 grossTokenAmount =
            saleToken.balanceOf(buyer) / 2;

        uint256 expectedTax = Math.mulDiv(
            grossTokenAmount,
            SELL_TAX_BPS,
            BPS
        );

        saleToken.approve(
            address(curve),
            grossTokenAmount
        );

        uint256 previousTax =
            saleToken.totalSellTaxCollected();

        curve.sell(grossTokenAmount, 0);

        vm.stopPrank();

        assertEq(
            saleToken.totalSellTaxCollected() - previousTax,
            expectedTax
        );
    }

    function testUnauthorizedUserCannotInitialize() public {
        BondingCurve newCurve = new BondingCurve(
            address(saleToken),
            address(paymentToken),
            CURVE_FEE_BPS,
            GRADUATION_TARGET
        );

        vm.prank(attacker);

        vm.expectRevert(
            BondingCurve.NotOwner.selector
        );

        newCurve.initialize(1 ether, 1e6);
    }

    function testUnauthorizedUserCannotGraduate() public {
        vm.prank(attacker);

        vm.expectRevert(
            BondingCurve.NotOwner.selector
        );

        curve.graduate();
    }

    function testUnauthorizedUserCannotMigrate() public {
        vm.prank(attacker);

        vm.expectRevert(
            BondingCurve.NotLiquidityManager.selector
        );

        curve.migrateReserves();
    }

    function testCannotInitializeTwice() public {
        vm.expectRevert(
            BondingCurve.AlreadyInitialized.selector
        );

        curve.initialize(1 ether, 1e6);
    }

    function testCannotMigrateBeforeGraduation() public {
        vm.expectRevert(
            LiquidityManager.CurveNotGraduated.selector
        );

        liquidityManager.migrate(address(curve));
    }

    function testCannotTradeAfterGraduation() public {
        _graduateCurve();

        vm.prank(buyer);

        vm.expectRevert(
            BondingCurve.AlreadyGraduated.selector
        );

        curve.buy(1e6, 0);
    }

    function testCannotSellAfterGraduation() public {
        _graduateCurve();

        vm.prank(buyer);

        vm.expectRevert(
            BondingCurve.AlreadyGraduated.selector
        );

        curve.sell(1 ether, 0);
    }

    function testSuccessfulReserveMigration() public {
        _graduateCurve();

        uint256 expectedTokenAmount =
            curve.saleTokenReserve();

        uint256 expectedPaymentAmount =
            curve.paymentTokenReserve();

        (
            uint256 tokenAmount,
            uint256 paymentAmount
        ) = liquidityManager.migrate(address(curve));

        assertEq(tokenAmount, expectedTokenAmount);
        assertEq(paymentAmount, expectedPaymentAmount);

        address pair = dexFactory.getPair(
            address(saleToken),
            address(paymentToken)
        );
        assertTrue(pair != address(0));

        // Reserves are now deposited into the DEX pair, not left in the manager.
        assertEq(saleToken.balanceOf(pair), expectedTokenAmount);
        assertEq(paymentToken.balanceOf(pair), expectedPaymentAmount);

        LiquidityManager.Migration memory migration =
            liquidityManager.getMigration(address(curve));
        assertTrue(migration.completed);
        assertEq(migration.pair, pair);
        assertGt(migration.lpTokenAmount, 0);
        assertTrue(curve.reservesMigrated());
    }

    function testCannotMigrateTwice() public {
        _graduateCurve();

        liquidityManager.migrate(address(curve));

        vm.expectRevert();

        liquidityManager.migrate(address(curve));
    }

    function testCannotMigrateUnapprovedCurve() public {
        BondingCurve anotherCurve = new BondingCurve(
            address(saleToken),
            address(paymentToken),
            CURVE_FEE_BPS,
            GRADUATION_TARGET
        );

        anotherCurve.setLiquidityManager(
            address(liquidityManager)
        );

        vm.expectRevert(
            LiquidityManager.CurveNotApproved.selector
        );

        liquidityManager.migrate(address(anotherCurve));
    }

    function testCurveFeeIsApplied() public {
        uint256 paymentAmount = 1_000e6;

        uint256 effectivePayment = Math.mulDiv(
            paymentAmount,
            BPS - CURVE_FEE_BPS,
            BPS
        );

        uint256 expectedGrossOutput = Math.mulDiv(
            INITIAL_TOKEN_SUPPLY,
            effectivePayment,
            INITIAL_PAYMENT_LIQUIDITY + paymentAmount
        );

        uint256 expectedTax = Math.mulDiv(
            expectedGrossOutput,
            BUY_TAX_BPS,
            BPS
        );

        uint256 expectedOutput =
            expectedGrossOutput - expectedTax;

        uint256 quotedOutput =
            curve.getAmountOutBuy(paymentAmount);

        assertEq(quotedOutput, expectedOutput);
    }

    function testZeroBuyTaxConfiguration() public {
        LaunchToken noTaxToken = new LaunchToken(
            "No Tax",
            "NOTAX",
            1_000_000 ether,
            creator,
            treasury,
            liquidityReceiver,
            address(this),
            0,
            0,
            4_000,
            3_000,
            2_000,
            1_000
        );

        assertEq(noTaxToken.buyTaxBps(), 0);
        assertEq(noTaxToken.sellTaxBps(), 0);
    }

    function testLiquidityManagerRecordsMigration() public {
        _graduateCurve();

        liquidityManager.migrate(address(curve));

        LiquidityManager.Migration memory migration =
            liquidityManager.getMigration(address(curve));

        assertEq(
            migration.bondingCurve,
            address(curve)
        );

        assertTrue(migration.completed);

        assertGt(migration.migratedAt, 0);
    }

    function testCurveReservesAreZeroAfterMigration() public {
        _graduateCurve();

        liquidityManager.migrate(address(curve));

        assertEq(curve.saleTokenReserve(), 0);
        assertEq(curve.paymentTokenReserve(), 0);
    }

    function _graduateCurve() internal {
        uint256 paymentNeeded =
            GRADUATION_TARGET -
            curve.paymentTokenReserve();

        paymentToken.mint(
            buyer,
            paymentNeeded
        );

        vm.startPrank(buyer);

        paymentToken.approve(
            address(curve),
            paymentNeeded
        );

        curve.buy(paymentNeeded, 0);

        vm.stopPrank();

        assertTrue(curve.graduated());
    }
}
