// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {LiquidityManager} from "../src/LiquidityManager.sol";
import {LaunchpadFactory} from "../src/LaunchpadFactory.sol";
import {LaunchToken} from "../src/LaunchToken.sol";
import {BondingCurve} from "../src/BondingCurve.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";

contract LiquidityManagerTest is Test {
    LiquidityManager public manager;
    LaunchpadFactory public factory;
    MockUSDC public usdc;

    LaunchToken public token;
    BondingCurve public curve;

    address public owner = address(0x1001);
    address public creator = address(0x1002);
    address public treasury = address(0x1003);
    address public liquidityReceiver = address(0x1004);
    address public attacker = address(0x9999);

    uint256 public constant INITIAL_SUPPLY = 1_000_000 ether;
    uint256 public constant INITIAL_USDC = 10_000 * 1e6;
    uint256 public constant GRADUATION_TARGET = 100_000 * 1e6;

    function setUp() public {
        usdc = new MockUSDC();

        // Deploy LiquidityManager as the expected owner.
        vm.prank(owner);
        manager = new LiquidityManager();

        factory = new LaunchpadFactory(address(usdc));

        usdc.mint(creator, 1_000_000 * 1e6);

        LaunchpadFactory.ProjectConfig memory config =
            LaunchpadFactory.ProjectConfig({
                tokenName: "Pegasus Token",
                tokenSymbol: "PEG",
                initialTokenSupply: INITIAL_SUPPLY,
                initialPaymentLiquidity: INITIAL_USDC,
                graduationTarget: GRADUATION_TARGET,
                treasury: treasury,
                liquidityReceiver: liquidityReceiver,
                liquidityManager: address(manager),
                buyTaxBps: 200,
                sellTaxBps: 300,
                creatorShareBps: 4000,
                treasuryShareBps: 3000,
                liquidityShareBps: 2000,
                burnShareBps: 1000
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
    }

    function testInitialConfiguration() public view {
        assertEq(manager.owner(), owner);
    }

    function testOwnerCanApproveCurve() public {
        vm.prank(owner);
        manager.approveCurve(address(curve));

        assertTrue(manager.approvedCurves(address(curve)));
    }

    function testOnlyOwnerCanApproveCurve() public {
        vm.prank(attacker);
        vm.expectRevert();

        manager.approveCurve(address(curve));
    }

    function testCannotMigrateUnapprovedCurve() public {
        vm.prank(attacker);
        vm.expectRevert();

        manager.migrate(address(curve));
    }

    function testCannotMigrateBeforeGraduation() public {
        vm.prank(owner);
        manager.approveCurve(address(curve));

        vm.prank(attacker);
        vm.expectRevert();

        manager.migrate(address(curve));
    }

    function testRevokeCurveApproval() public {
        vm.startPrank(owner);

        manager.approveCurve(address(curve));
        manager.revokeCurve(address(curve));

        vm.stopPrank();

        assertFalse(manager.approvedCurves(address(curve)));
    }

    function testMigrationAfterGraduation() public {
        vm.prank(owner);
        manager.approveCurve(address(curve));

        uint256 paymentNeeded =
            GRADUATION_TARGET -
            curve.paymentTokenReserve() +
            1;

        usdc.mint(address(this), paymentNeeded);

        usdc.approve(address(curve), paymentNeeded);

        curve.buy(paymentNeeded, 0);

        assertTrue(curve.graduated());

        uint256 expectedSaleTokens = curve.saleTokenReserve();
        uint256 expectedPaymentTokens = curve.paymentTokenReserve();

        manager.migrate(address(curve));

        assertEq(
            token.balanceOf(address(manager)),
            expectedSaleTokens
        );

        assertEq(
            usdc.balanceOf(address(manager)),
            expectedPaymentTokens
        );

        assertTrue(curve.reservesMigrated());
    }

    function testCannotMigrateTwice() public {
        vm.prank(owner);
        manager.approveCurve(address(curve));

        uint256 paymentNeeded =
            GRADUATION_TARGET -
            curve.paymentTokenReserve() +
            1;

        usdc.mint(address(this), paymentNeeded);
        usdc.approve(address(curve), paymentNeeded);

        curve.buy(paymentNeeded, 0);

        manager.migrate(address(curve));

        vm.expectRevert();

        manager.migrate(address(curve));
    }

    function testMigrationRecord() public {
        vm.prank(owner);
        manager.approveCurve(address(curve));

        uint256 paymentNeeded =
            GRADUATION_TARGET -
            curve.paymentTokenReserve() +
            1;

        usdc.mint(address(this), paymentNeeded);
        usdc.approve(address(curve), paymentNeeded);

        curve.buy(paymentNeeded, 0);

        manager.migrate(address(curve));

        LiquidityManager.Migration memory migration =
            manager.getMigration(address(curve));

        assertEq(migration.bondingCurve, address(curve));
        assertEq(migration.saleToken, address(token));
        assertEq(migration.paymentToken, address(usdc));
        assertTrue(migration.completed);
    }
}