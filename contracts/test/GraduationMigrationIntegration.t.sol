// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {BondingCurve} from "../src/BondingCurve.sol";
import {LiquidityManager} from "../src/LiquidityManager.sol";
import {MockV2Factory} from "../src/mocks/MockV2Factory.sol";
import {MockV2Router} from "../src/mocks/MockV2Router.sol";

/// @dev ERC20 test token exposing the tax getters and pair-registration hook
/// expected by the project's BondingCurve and LiquidityManager.
contract EndToEndLaunchToken is ERC20 {
    uint256 public buyTaxBps;
    uint256 public sellTaxBps;
    address public registeredLiquidityPair;

    constructor() ERC20("End-to-End Launch Token", "E2E") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function setTaxRates(uint256 buyBps, uint256 sellBps) external {
        buyTaxBps = buyBps;
        sellTaxBps = sellBps;
    }

    function registerTradingVenue(address pair) external {
        require(pair != address(0), "zero pair");
        require(registeredLiquidityPair == address(0), "pair already registered");
        registeredLiquidityPair = pair;
    }
}

contract EndToEndPaymentToken is ERC20 {
    constructor() ERC20("Mock USD", "mUSD") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

/// @dev Captures LP tokens to prove the manager transferred them to a locker.
contract EndToEndLPLocker {
    struct Lock {
        address lpToken;
        uint256 amount;
        address beneficiary;
        uint256 unlockTime;
    }

    uint256 public nextLockId = 1;
    mapping(uint256 => Lock) public locks;

    function lock(
        address lpToken,
        uint256 amount,
        address beneficiary,
        uint256 unlockTime
    ) external returns (uint256 lockId) {
        require(
            IERC20(lpToken).transferFrom(msg.sender, address(this), amount),
            "LP transfer failed"
        );

        lockId = nextLockId++;
        locks[lockId] = Lock(lpToken, amount, beneficiary, unlockTime);
    }
}

/// @notice Exercises the real BondingCurve and LiquidityManager together.
/// @dev Uses simplified local DEX mocks, not production Uniswap contracts.
contract GraduationMigrationIntegrationTest is Test {
    uint256 private constant INITIAL_SALE_RESERVE = 10_000_000 ether;
    uint256 private constant INITIAL_PAYMENT_RESERVE = 1_000 ether;
    uint256 private constant GRADUATION_TARGET = 1_500 ether;
    uint256 private constant BUY_AMOUNT = 500 ether;

    address private constant INVESTOR = address(0xA11CE);
    address private constant LP_BENEFICIARY = address(0xBEEF);

    EndToEndLaunchToken private saleToken;
    EndToEndPaymentToken private paymentToken;
    BondingCurve private curve;
    LiquidityManager private manager;
    MockV2Factory private dexFactory;
    MockV2Router private router;
    EndToEndLPLocker private locker;

    function setUp() public {
        saleToken = new EndToEndLaunchToken();
        paymentToken = new EndToEndPaymentToken();

        saleToken.setTaxRates(0, 0);

        dexFactory = new MockV2Factory();
        router = new MockV2Router(address(dexFactory), address(0));
        dexFactory.setRouter(address(router));

        locker = new EndToEndLPLocker();
        manager = new LiquidityManager();

        manager.configureDex(
            address(router),
            address(dexFactory),
            address(locker),
            0, // no slippage tolerance in this deterministic integration test
            30 days,
            LP_BENEFICIARY,
            false
        );

        curve = new BondingCurve(
            address(saleToken),
            address(paymentToken),
            0, // bonding-curve fee
            GRADUATION_TARGET
        );

        curve.setLiquidityManager(address(manager));

        saleToken.mint(address(this), INITIAL_SALE_RESERVE);
        paymentToken.mint(address(this), INITIAL_PAYMENT_RESERVE);

        saleToken.approve(address(curve), INITIAL_SALE_RESERVE);
        paymentToken.approve(address(curve), INITIAL_PAYMENT_RESERVE);

        curve.initialize(
            INITIAL_SALE_RESERVE,
            INITIAL_PAYMENT_RESERVE
        );

        paymentToken.mint(INVESTOR, BUY_AMOUNT);
    }

    function testBuyTriggersGraduationThenRealCurveReservesMigrate() public {
        manager.approveCurve(address(curve));

        vm.startPrank(INVESTOR);
        paymentToken.approve(address(curve), BUY_AMOUNT);
        uint256 tokensReceived = curve.buy(BUY_AMOUNT, 1);
        vm.stopPrank();

        assertGt(tokensReceived, 0);
        assertTrue(curve.graduated());
        assertFalse(curve.reservesMigrated());

        uint256 expectedSaleReserve = curve.saleTokenReserve();
        uint256 expectedPaymentReserve = curve.paymentTokenReserve();

        assertEq(expectedPaymentReserve, GRADUATION_TARGET);

        (uint256 migratedSale, uint256 migratedPayment) =
            manager.migrate(address(curve));

        assertEq(migratedSale, expectedSaleReserve);
        assertEq(migratedPayment, expectedPaymentReserve);

        assertTrue(curve.reservesMigrated());
        assertEq(curve.saleTokenReserve(), 0);
        assertEq(curve.paymentTokenReserve(), 0);
        assertEq(saleToken.balanceOf(address(curve)), 0);
        assertEq(paymentToken.balanceOf(address(curve)), 0);

        address pair = dexFactory.getPair(
            address(saleToken),
            address(paymentToken)
        );

        assertTrue(pair != address(0));
        assertEq(saleToken.registeredLiquidityPair(), pair);

        LiquidityManager.Migration memory migration =
            manager.getMigration(address(curve));

        assertTrue(migration.completed);
        assertEq(migration.bondingCurve, address(curve));
        assertEq(migration.pair, pair);
        assertGt(migration.lpTokenAmount, 0);
        assertEq(migration.saleTokenUsed, migratedSale);
        assertEq(migration.paymentTokenUsed, migratedPayment);

        (address lockedPair, uint256 lockedAmount, address beneficiary, uint256 unlockTime) =
            locker.locks(1);

        assertEq(lockedPair, pair);
        assertEq(lockedAmount, migration.lpTokenAmount);
        assertEq(beneficiary, LP_BENEFICIARY);
        assertEq(unlockTime, block.timestamp + 30 days);
        assertEq(IERC20(pair).balanceOf(address(locker)), migration.lpTokenAmount);
    }

    function testCannotTradeAfterGraduation() public {
        vm.startPrank(INVESTOR);
        paymentToken.approve(address(curve), BUY_AMOUNT);
        curve.buy(BUY_AMOUNT, 1);
        vm.stopPrank();

        assertTrue(curve.graduated());

        vm.expectRevert(BondingCurve.AlreadyGraduated.selector);
        vm.prank(INVESTOR);
        curve.buy(1 ether, 0);
    }

    function testOnlyConfiguredLiquidityManagerCanPullCurveReserves() public {
        vm.startPrank(INVESTOR);
        paymentToken.approve(address(curve), BUY_AMOUNT);
        curve.buy(BUY_AMOUNT, 1);
        vm.stopPrank();

        vm.expectRevert(BondingCurve.NotLiquidityManager.selector);
        curve.migrateReserves();
    }
}
