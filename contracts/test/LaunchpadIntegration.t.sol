// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {LaunchpadFactory} from "../src/LaunchpadFactory.sol";
import {LaunchToken} from "../src/LaunchToken.sol";
import {BondingCurve} from "../src/BondingCurve.sol";
import {LiquidityManager} from "../src/LiquidityManager.sol";
import {MockV2Factory} from "../src/mocks/MockV2Factory.sol";
import {MockV2Router} from "../src/mocks/MockV2Router.sol";
import {LPTokenLocker} from "../src/LPTokenLocker.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";

contract LaunchpadIntegrationTest is Test {
    LaunchpadFactory public factory;
    LiquidityManager public liquidityManager;
    MockUSDC public usdc;
    MockV2Factory public dexFactory;
    MockV2Router public router;
    LPTokenLocker public lpLocker;

    LaunchToken public token;
    BondingCurve public curve;

    address public creator = address(0x1001);
    address public treasury = address(0x1002);
    address public liquidityReceiver = address(0x1003);

    address public alice = address(0x2001);
    address public bob = address(0x2002);

    uint256 public constant INITIAL_SUPPLY = 1_000_000 ether;
    uint256 public constant INITIAL_USDC = 10_000 * 1e6;
    uint256 public constant GRADUATION_TARGET = 100_000 * 1e6;

    function setUp() public {
        usdc = new MockUSDC();

        factory = new LaunchpadFactory(address(usdc));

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

        usdc.mint(creator, 1_000_000 * 1e6);
        usdc.mint(alice, 1_000_000 * 1e6);
        usdc.mint(bob, 1_000_000 * 1e6);

        LaunchpadFactory.ProjectConfig memory config =
            LaunchpadFactory.ProjectConfig({
                tokenName: "Pegasus Token",
                tokenSymbol: "PEG",
                initialTokenSupply: INITIAL_SUPPLY,
                initialPaymentLiquidity: INITIAL_USDC,
                graduationTarget: GRADUATION_TARGET,
                treasury: treasury,
                liquidityReceiver: liquidityReceiver,
                liquidityManager: address(liquidityManager),
                buyTaxBps: 200,
                sellTaxBps: 300,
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

        vm.startPrank(alice);

        usdc.approve(address(curve), type(uint256).max);
        token.approve(address(curve), type(uint256).max);

        vm.stopPrank();

        vm.startPrank(bob);

        usdc.approve(address(curve), type(uint256).max);
        token.approve(address(curve), type(uint256).max);

        vm.stopPrank();

        liquidityManager.approveCurve(address(curve));
    }

    // =============================================================
    // PROJECT DEPLOYMENT
    // =============================================================

    function testProjectDeployment() public view {
        assertTrue(address(token) != address(0));
        assertTrue(address(curve) != address(0));

        assertEq(token.creator(), creator);
        assertEq(address(curve.saleToken()), address(token));
        assertEq(address(curve.paymentToken()), address(usdc));
    }

    // =============================================================
    // INITIALIZATION
    // =============================================================

    function testProjectInitialization() public view {
        assertTrue(curve.initialized());

        assertEq(curve.saleTokenReserve(), INITIAL_SUPPLY);
        assertEq(curve.paymentTokenReserve(), INITIAL_USDC);
    }

    // =============================================================
    // ALICE BUYS TOKENS
    // =============================================================

    function testInvestorBuysTokens() public {
        uint256 paymentAmount = 1_000 * 1e6;

        uint256 expectedNet = curve.getAmountOutBuy(paymentAmount);

        vm.prank(alice);

        uint256 received = curve.buy(
            paymentAmount,
            expectedNet
        );

        assertEq(received, expectedNet);
        assertEq(token.balanceOf(alice), expectedNet);

        assertEq(
            curve.paymentTokenReserve(),
            INITIAL_USDC + paymentAmount
        );
    }

    // =============================================================
    // ALICE SELLS TOKENS
    // =============================================================

    function testInvestorSellsTokens() public {
        vm.prank(alice);
        curve.buy(1_000 * 1e6, 0);

        uint256 aliceTokenBalance = token.balanceOf(alice);
        uint256 amountToSell = aliceTokenBalance / 2;

        uint256 expectedPayment =
            curve.getAmountOutSell(amountToSell);

        uint256 paymentBefore = usdc.balanceOf(alice);

        vm.prank(alice);

        uint256 received = curve.sell(
            amountToSell,
            expectedPayment
        );

        assertEq(received, expectedPayment);

        assertEq(
            usdc.balanceOf(alice),
            paymentBefore + received
        );
    }

    // =============================================================
    // TWO INVESTORS PARTICIPATE
    // =============================================================

    function testMultipleInvestors() public {
        vm.prank(alice);
        curve.buy(1_000 * 1e6, 0);

        vm.prank(bob);
        curve.buy(2_000 * 1e6, 0);

        assertTrue(token.balanceOf(alice) > 0);
        assertTrue(token.balanceOf(bob) > 0);

        assertTrue(curve.paymentTokenReserve() > INITIAL_USDC);
    }

    // =============================================================
    // BUY AND SELL TAXES
    // =============================================================

    function testTaxAccountingAcrossTrading() public {
        vm.prank(alice);
        curve.buy(1_000 * 1e6, 0);

        uint256 buyTax = token.totalBuyTaxCollected();

        assertTrue(buyTax > 0);

        uint256 aliceBalance = token.balanceOf(alice);

        vm.prank(alice);
        curve.sell(aliceBalance / 2, 0);

        assertTrue(token.totalSellTaxCollected() > 0);

        assertEq(
            token.totalTaxCollected(),
            token.totalBuyTaxCollected() +
            token.totalSellTaxCollected()
        );
    }

    // =============================================================
    // GRADUATION
    // =============================================================

    function testGraduation() public {
        uint256 paymentNeeded =
            GRADUATION_TARGET -
            curve.paymentTokenReserve() +
            1;

        usdc.mint(alice, paymentNeeded);

        vm.prank(alice);
        curve.buy(paymentNeeded, 0);

        assertTrue(curve.graduated());
    }

    // =============================================================
    // RESERVE MIGRATION
    // =============================================================

    function testReserveMigration() public {
        uint256 paymentNeeded =
            GRADUATION_TARGET -
            curve.paymentTokenReserve() +
            1;

        usdc.mint(alice, paymentNeeded);

        vm.prank(alice);
        curve.buy(paymentNeeded, 0);

        uint256 expectedSaleTokens = curve.saleTokenReserve();
        uint256 expectedPaymentTokens = curve.paymentTokenReserve();

        liquidityManager.migrate(address(curve));

        assertTrue(curve.reservesMigrated());

        address pair = dexFactory.getPair(address(token), address(usdc));
        assertTrue(pair != address(0));

        // The manager supplies the migrated reserves to the DEX pair.
        assertEq(token.balanceOf(pair), expectedSaleTokens);
        assertEq(usdc.balanceOf(pair), expectedPaymentTokens);

        LiquidityManager.Migration memory migration =
            liquidityManager.getMigration(address(curve));
        assertTrue(migration.completed);
        assertEq(migration.pair, pair);
        assertGt(migration.lpTokenAmount, 0);
    }

    // =============================================================
    // MIGRATION RECORD
    // =============================================================

    function testMigrationRecord() public {
        uint256 paymentNeeded =
            GRADUATION_TARGET -
            curve.paymentTokenReserve() +
            1;

        usdc.mint(alice, paymentNeeded);

        vm.prank(alice);
        curve.buy(paymentNeeded, 0);

        liquidityManager.migrate(address(curve));

        LiquidityManager.Migration memory migration =
            liquidityManager.getMigration(address(curve));

        assertTrue(migration.completed);

        assertEq(migration.bondingCurve, address(curve));
        assertEq(migration.saleToken, address(token));
        assertEq(migration.paymentToken, address(usdc));
        assertTrue(migration.pair != address(0));
        assertGt(migration.lpTokenAmount, 0);
    }

    // =============================================================
    // NO SECOND MIGRATION
    // =============================================================

    function testCannotMigrateTwice() public {
        uint256 paymentNeeded =
            GRADUATION_TARGET -
            curve.paymentTokenReserve() +
            1;

        usdc.mint(alice, paymentNeeded);

        vm.prank(alice);
        curve.buy(paymentNeeded, 0);

        liquidityManager.migrate(address(curve));

        vm.expectRevert();

        liquidityManager.migrate(address(curve));
    }
}