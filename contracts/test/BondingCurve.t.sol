
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

import {LaunchpadFactory} from "../src/LaunchpadFactory.sol";
import {LaunchToken} from "../src/LaunchToken.sol";
import {BondingCurve} from "../src/BondingCurve.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";

contract BondingCurveTest is Test {
    LaunchpadFactory public factory;
    MockUSDC public usdc;

    LaunchToken public token;
    BondingCurve public curve;

    address public creator = address(0x1001);
    address public treasury = address(0x1002);
    address public liquidityReceiver = address(0x1003);
    address public liquidityManager = address(0x1004);

    address public alice = address(0x2001);
    address public bob = address(0x2002);

    uint256 public constant INITIAL_SUPPLY = 1_000_000 ether;

    uint256 public constant INITIAL_USDC = 10_000 * 1e6;

    uint256 public constant GRADUATION_TARGET = 100_000 * 1e6;

    uint256 public constant CURVE_FEE_BPS = 100;
    uint256 public constant BUY_TAX_BPS = 200;
    uint256 public constant SELL_TAX_BPS = 300;
    uint256 public constant BPS = 10_000;

    // ------------------------------------------------------------
    // SETUP
    // ------------------------------------------------------------

    function setUp() public {
        usdc = new MockUSDC();

        factory = new LaunchpadFactory(address(usdc));

        usdc.mint(creator, 1_000_000 * 1e6);
        usdc.mint(alice, 100_000 * 1e6);
        usdc.mint(bob, 100_000 * 1e6);

        LaunchpadFactory.ProjectConfig memory config =
            LaunchpadFactory.ProjectConfig({
                tokenName: "Pegasus Token",
                tokenSymbol: "PEG",
                initialTokenSupply: INITIAL_SUPPLY,
                initialPaymentLiquidity: INITIAL_USDC,
                graduationTarget: GRADUATION_TARGET,
                treasury: treasury,
                liquidityReceiver: liquidityReceiver,
                liquidityManager: liquidityManager,
                buyTaxBps: BUY_TAX_BPS,
                sellTaxBps: SELL_TAX_BPS,
                creatorShareBps: 4000,
                treasuryShareBps: 3000,
                liquidityShareBps: 2000,
                burnShareBps: 1000,
                imageURI: "ipfs://bafybeigdyrzt5sfp7udm7hu76uh7y26nf3i2q4d2w7x4k2n2j5w3v6q"
            });

        vm.startPrank(creator);

        usdc.approve(address(factory), type(uint256).max);

        (
            uint256 projectId,
            address tokenAddress,
            address curveAddress
        ) = factory.createProject(config);

        token = LaunchToken(tokenAddress);
        curve = BondingCurve(curveAddress);

        token.approve(address(factory), INITIAL_SUPPLY);

        factory.initializeProject(projectId);

        vm.stopPrank();

        vm.prank(alice);
        usdc.approve(address(curve), type(uint256).max);

        vm.prank(bob);
        usdc.approve(address(curve), type(uint256).max);

        vm.prank(alice);
        token.approve(address(curve), type(uint256).max);

        vm.prank(bob);
        token.approve(address(curve), type(uint256).max);
    }

    // ------------------------------------------------------------
    // TEST 1: INITIAL RESERVES
    // ------------------------------------------------------------

    function testInitialReserves() public view {
        assertEq(curve.saleTokenReserve(), INITIAL_SUPPLY);
        assertEq(curve.paymentTokenReserve(), INITIAL_USDC);
        assertFalse(curve.graduated());
    }

    // ------------------------------------------------------------
    // TEST 2: BUY TOKENS
    // ------------------------------------------------------------

    function testBuyTokens() public {
        uint256 paymentAmount = 100 * 1e6;

        uint256 expectedOutput =
            curve.getAmountOutBuy(paymentAmount);

        vm.prank(alice);

        uint256 received = curve.buy(
            paymentAmount,
            expectedOutput
        );

        assertEq(received, expectedOutput);
        assertEq(token.balanceOf(alice), expectedOutput);

        assertEq(
            usdc.balanceOf(alice),
            100_000 * 1e6 - paymentAmount
        );

        assertEq(
            curve.paymentTokenReserve(),
            INITIAL_USDC + paymentAmount
        );
    }

    // ------------------------------------------------------------
    // TEST 3: BUY SLIPPAGE PROTECTION
    // ------------------------------------------------------------

    function testBuySlippageProtection() public {
        vm.expectRevert(
            BondingCurve.SlippageExceeded.selector
        );

        vm.prank(alice);

        curve.buy(100 * 1e6, INITIAL_SUPPLY);
    }

    // ------------------------------------------------------------
    // TEST 4: SELL TOKENS
    // ------------------------------------------------------------

    function testSellTokens() public {
        uint256 paymentAmount = 100 * 1e6;

        uint256 expectedTokens =
            curve.getAmountOutBuy(paymentAmount);

        vm.prank(alice);
        curve.buy(paymentAmount, expectedTokens);

        uint256 tokenAmount = token.balanceOf(alice);

        uint256 expectedPayment =
            curve.getAmountOutSell(tokenAmount);

        uint256 paymentBefore = usdc.balanceOf(alice);

        vm.prank(alice);

        uint256 receivedPayment = curve.sell(
            tokenAmount,
            expectedPayment
        );

        assertEq(receivedPayment, expectedPayment);

        assertEq(
            usdc.balanceOf(alice),
            paymentBefore + receivedPayment
        );
    }

    // ------------------------------------------------------------
    // TEST 5: SELL SLIPPAGE PROTECTION
    // ------------------------------------------------------------

    function testSellSlippageProtection() public {
        uint256 paymentAmount = 100 * 1e6;

        uint256 expectedTokens =
            curve.getAmountOutBuy(paymentAmount);

        vm.prank(alice);
        curve.buy(paymentAmount, expectedTokens);

        uint256 tokenAmount = token.balanceOf(alice);

        vm.expectRevert(
            BondingCurve.SlippageExceeded.selector
        );

        vm.prank(alice);

        curve.sell(tokenAmount, type(uint256).max);
    }

    // ------------------------------------------------------------
    // TEST 6: BUY TAX ACCOUNTING
    // ------------------------------------------------------------

    function testBuyTaxAccounting() public {
        uint256 paymentAmount = 100 * 1e6;

        uint256 effectivePayment = Math.mulDiv(
            paymentAmount,
            BPS - CURVE_FEE_BPS,
            BPS
        );

        uint256 expectedGrossTokens = Math.mulDiv(
            INITIAL_SUPPLY,
            effectivePayment,
            INITIAL_USDC + paymentAmount
        );

        uint256 expectedTax = Math.mulDiv(
            expectedGrossTokens,
            BUY_TAX_BPS,
            BPS
        );

        uint256 expectedNetTokens =
            curve.getAmountOutBuy(paymentAmount);

        assertEq(
            expectedNetTokens,
            expectedGrossTokens - expectedTax
        );

        vm.prank(alice);
        curve.buy(paymentAmount, expectedNetTokens);

        assertEq(
            token.totalBuyTaxCollected(),
            expectedTax
        );
    }

    // ------------------------------------------------------------
    // TEST 7: SELL TAX ACCOUNTING
    // ------------------------------------------------------------

    function testSellTaxAccounting() public {
        uint256 paymentAmount = 100 * 1e6;

        uint256 expectedTokens =
            curve.getAmountOutBuy(paymentAmount);

        vm.prank(alice);
        curve.buy(paymentAmount, expectedTokens);

        uint256 tokenAmount = token.balanceOf(alice);

        uint256 expectedTax = Math.mulDiv(
            tokenAmount,
            SELL_TAX_BPS,
            BPS
        );

        vm.prank(alice);
        curve.sell(tokenAmount, 0);

        assertEq(
            token.totalSellTaxCollected(),
            expectedTax
        );
    }

    // ------------------------------------------------------------
    // TEST 8: CURRENT K
    // ------------------------------------------------------------

    function testConstantProductInvariant() public {
        uint256 initialK = INITIAL_SUPPLY * INITIAL_USDC;

        vm.prank(alice);
        curve.buy(100 * 1e6, 0);

        assertGe(curve.currentK(), initialK);
    }

    // ------------------------------------------------------------
    // TEST 9: UNAUTHORIZED GRADUATION
    // ------------------------------------------------------------

    function testUnauthorizedGraduation() public {
        vm.expectRevert(
            BondingCurve.NotOwner.selector
        );

        vm.prank(alice);

        curve.graduate();
    }

    // ------------------------------------------------------------
    // TEST 10: GRADUATION TARGET
    // ------------------------------------------------------------

    function testGraduationAfterTargetReached() public {
        uint256 remaining =
            GRADUATION_TARGET - curve.paymentTokenReserve();

        uint256 paymentAmount = remaining + 1;

        uint256 output =
            curve.getAmountOutBuy(paymentAmount);

        vm.prank(alice);

        curve.buy(paymentAmount, output);

        assertTrue(curve.graduated());
    }
}
