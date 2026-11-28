// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

import {LaunchpadFactory} from "../src/LaunchpadFactory.sol";
import {LaunchToken} from "../src/LaunchToken.sol";
import {BondingCurve} from "../src/BondingCurve.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";

contract LaunchTokenTest is Test {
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

    uint256 public constant BUY_TAX_BPS = 200;
    uint256 public constant SELL_TAX_BPS = 300;
    uint256 public constant CURVE_FEE_BPS = 100;
    uint256 public constant BPS = 10_000;

    function setUp() public {
        usdc = new MockUSDC();

        factory = new LaunchpadFactory(address(usdc));

        usdc.mint(creator, 1_000_000 * 1e6);
        usdc.mint(alice, 100_000 * 1e6);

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

        vm.startPrank(alice);

        usdc.approve(address(curve), type(uint256).max);
        token.approve(address(curve), type(uint256).max);

        vm.stopPrank();
    }

    // =============================================================
    // INITIAL SUPPLY
    // =============================================================

    function testInitialSupply() public view {
        assertEq(token.totalSupply(), INITIAL_SUPPLY);
        assertEq(token.balanceOf(address(curve)), INITIAL_SUPPLY);
    }

    // =============================================================
    // TOKEN METADATA
    // =============================================================

    function testTokenMetadata() public view {
        assertEq(token.name(), "Pegasus Token");
        assertEq(token.symbol(), "PEG");
        assertEq(token.decimals(), 18);
    }

    // =============================================================
    // CREATOR CONFIGURATION
    // =============================================================

    function testCreatorConfiguration() public view {
        assertEq(token.creator(), creator);
        assertEq(token.treasury(), treasury);
        assertEq(token.liquidityReceiver(), liquidityReceiver);
        assertEq(token.buyTaxBps(), BUY_TAX_BPS);
        assertEq(token.sellTaxBps(), SELL_TAX_BPS);
    }

    // =============================================================
    // BUY TAX
    // =============================================================

    function testBuyTax() public {
        uint256 paymentAmount = 100 * 1e6;

        uint256 grossAmount = _expectedGrossBuyAmount(paymentAmount);

        uint256 expectedTax = Math.mulDiv(
            grossAmount,
            BUY_TAX_BPS,
            BPS
        );

        uint256 expectedNetAmount = grossAmount - expectedTax;

        vm.prank(alice);
        curve.buy(paymentAmount, 0);

        assertEq(token.totalBuyTaxCollected(), expectedTax);
        assertEq(token.balanceOf(alice), expectedNetAmount);
    }

    // =============================================================
    // BUY TAX DISTRIBUTION
    // =============================================================

    function testBuyTaxDistribution() public {
        uint256 paymentAmount = 100 * 1e6;

        uint256 grossAmount = _expectedGrossBuyAmount(paymentAmount);

        uint256 taxAmount = Math.mulDiv(
            grossAmount,
            BUY_TAX_BPS,
            BPS
        );

        // Calculate the distribution using the token's configured shares.
        // The current LaunchToken exposes the share values, not
        // a public calculateDistribution() function.
        uint256 creatorAmount = Math.mulDiv(
            taxAmount,
            token.creatorShareBps(),
            BPS
        );

        uint256 treasuryAmount = Math.mulDiv(
            taxAmount,
            token.treasuryShareBps(),
            BPS
        );

        uint256 liquidityAmount = Math.mulDiv(
            taxAmount,
            token.liquidityShareBps(),
            BPS
        );

        // Assign any rounding remainder to the burn allocation,
        // matching LaunchToken._transferWithTax().
        uint256 burnAmount =
            taxAmount -
            creatorAmount -
            treasuryAmount -
            liquidityAmount;

        uint256 creatorBefore = token.balanceOf(creator);
        uint256 treasuryBefore = token.balanceOf(treasury);
        uint256 liquidityBefore = token.balanceOf(liquidityReceiver);
        uint256 burnedBefore = token.totalBurned();

        vm.prank(alice);
        curve.buy(paymentAmount, 0);

        assertEq(
            token.balanceOf(creator),
            creatorBefore + creatorAmount
        );

        assertEq(
            token.balanceOf(treasury),
            treasuryBefore + treasuryAmount
        );

        assertEq(
            token.balanceOf(liquidityReceiver),
            liquidityBefore + liquidityAmount
        );

        assertEq(
            token.totalBurned() - burnedBefore,
            burnAmount
        );
    }

    // =============================================================
    // SELL TAX
    // =============================================================

    function testSellTax() public {
        vm.prank(alice);
        curve.buy(100 * 1e6, 0);

        uint256 aliceBalance = token.balanceOf(alice);

        uint256 expectedTax = Math.mulDiv(
            aliceBalance,
            SELL_TAX_BPS,
            BPS
        );

        vm.prank(alice);
        curve.sell(aliceBalance, 0);

        assertEq(token.totalSellTaxCollected(), expectedTax);
    }

    // =============================================================
    // WALLET TO WALLET TRANSFER
    // =============================================================

    function testWalletTransferHasNoTax() public {
        vm.prank(alice);
        curve.buy(100 * 1e6, 0);

        uint256 amount = token.balanceOf(alice) / 2;

        uint256 taxBefore = token.totalBuyTaxCollected();

        vm.prank(alice);
        token.transfer(bob, amount);

        assertEq(token.balanceOf(bob), amount);
        assertEq(token.totalBuyTaxCollected(), taxBefore);
    }

    // =============================================================
    // TAX-FREE TRANSFER
    // =============================================================

    function testTaxFreeTransfer() public {
        vm.prank(alice);
        curve.buy(100 * 1e6, 0);

        uint256 amount = token.balanceOf(alice) / 2;

        vm.prank(creator);
        token.setTaxFreeTransfer(alice, bob, true);

        uint256 taxBefore = token.totalTaxCollected();

        vm.prank(alice);
        token.transfer(bob, amount);

        assertEq(token.balanceOf(bob), amount);
        assertEq(token.totalTaxCollected(), taxBefore);
    }

    // =============================================================
    // FACTORY CONFIGURATION DISABLED
    // =============================================================

    function testFactoryConfigurationDisabled() public {
        assertFalse(token.factoryConfigurationEnabled());

        vm.expectRevert();

        vm.prank(address(factory));
        token.setTradingVenue(bob, true);
    }

    // =============================================================
    // TAX CALCULATION
    // =============================================================

    function testCalculateBuyTax() public view {
        uint256 amount = 100_000 ether;

        uint256 expected = Math.mulDiv(
            amount,
            BUY_TAX_BPS,
            BPS
        );

        assertEq(token.calculateBuyTax(amount), expected);
    }

    // =============================================================
    // TOTAL TAX ACCOUNTING
    // =============================================================

    function testTotalTaxCollected() public {
        vm.prank(alice);
        curve.buy(100 * 1e6, 0);

        uint256 buyTax = token.totalBuyTaxCollected();

        uint256 aliceBalance = token.balanceOf(alice);

        vm.prank(alice);
        curve.sell(aliceBalance, 0);

        assertEq(
            token.totalTaxCollected(),
            buyTax + token.totalSellTaxCollected()
        );
    }

    // =============================================================
    // HELPERS
    // =============================================================

    function _expectedGrossBuyAmount(
        uint256 paymentAmount
    ) internal pure returns (uint256) {
        uint256 effectivePayment = Math.mulDiv(
            paymentAmount,
            BPS - CURVE_FEE_BPS,
            BPS
        );

        return Math.mulDiv(
            INITIAL_SUPPLY,
            effectivePayment,
            INITIAL_USDC + paymentAmount
        );
    }
}