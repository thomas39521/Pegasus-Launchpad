// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {LiquidityManager} from "../src/LiquidityManager.sol";
import {MockV2Factory} from "../src/mocks/MockV2Factory.sol";
import {MockV2Router} from "../src/mocks/MockV2Router.sol";
import {LPTokenLocker} from "../src/LPTokenLocker.sol";

/// @dev Test token with the pair-registration hook required by LiquidityManager.
contract MigrationTestToken is ERC20 {
    address public registeredPair;

    constructor(string memory name_, string memory symbol_)
        ERC20(name_, symbol_)
    {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function registerTradingVenue(address pair) external {
        require(pair != address(0), "zero pair");
        require(registeredPair == address(0), "already registered");
        registeredPair = pair;
    }
}

/// @dev Mimics the migration interface exposed by BondingCurve.
contract MockGraduatedCurve {
    IERC20 public immutable saleToken;
    IERC20 public immutable paymentToken;

    bool public graduated;
    bool public reservesMigrated;

    uint256 public tokenAmount;
    uint256 public paymentAmount;
    address public immutable curveOwner;
    address public liquidityManager;

    error NotLiquidityManager();
    error NotGraduated();
    error AlreadyMigrated();

    constructor(
        IERC20 saleToken_,
        IERC20 paymentToken_,
        uint256 tokenAmount_,
        uint256 paymentAmount_
    ) {
        saleToken = saleToken_;
        paymentToken = paymentToken_;
        tokenAmount = tokenAmount_;
        paymentAmount = paymentAmount_;
        curveOwner = msg.sender;
    }

    function setLiquidityManager(address manager) external {
        require(msg.sender == curveOwner, "not owner");
        liquidityManager = manager;
    }

    function setGraduated(bool value) external {
        require(msg.sender == curveOwner, "not owner");
        graduated = value;
    }

    function migrateReserves()
        external
        returns (uint256 migratedTokenAmount, uint256 migratedPaymentAmount)
    {
        if (msg.sender != liquidityManager) revert NotLiquidityManager();
        if (!graduated) revert NotGraduated();
        if (reservesMigrated) revert AlreadyMigrated();

        reservesMigrated = true;
        migratedTokenAmount = tokenAmount;
        migratedPaymentAmount = paymentAmount;

        require(saleToken.transfer(msg.sender, tokenAmount), "token transfer");
        require(paymentToken.transfer(msg.sender, paymentAmount), "payment transfer");
    }
}

/// @dev Minimal lock contract matching the ILiquidityLocker interface.
contract MockLPTokenLocker {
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
        require(IERC20(lpToken).transferFrom(msg.sender, address(this), amount), "LP transfer");
        lockId = nextLockId++;
        locks[lockId] = Lock(lpToken, amount, beneficiary, unlockTime);
    }
}

contract LiquidityManagerTest is Test {
    uint256 private constant TOKEN_AMOUNT = 1_000_000 ether;
    uint256 private constant PAYMENT_AMOUNT = 100_000 ether;

    address private beneficiary = address(0xBEEF);

    MigrationTestToken private sale;
    MigrationTestToken private payment;
    MockV2Factory private dexFactory;
    MockV2Router private router;
    MockLPTokenLocker private locker;
    LiquidityManager private manager;
    MockGraduatedCurve private curve;

    function setUp() public {
        sale = new MigrationTestToken("Launch Token", "LAUNCH");
        payment = new MigrationTestToken("Mock USD", "mUSD");

        dexFactory = new MockV2Factory();
        router = new MockV2Router(address(dexFactory), address(0));
        dexFactory.setRouter(address(router));

        locker = new MockLPTokenLocker();
        manager = new LiquidityManager();

        manager.configureDex(
            address(router),
            address(dexFactory),
            address(locker),
            100, // 1% slippage tolerance
            30 days,
            beneficiary,
            false // lock LP tokens
        );

        curve = new MockGraduatedCurve(
            IERC20(address(sale)),
            IERC20(address(payment)),
            TOKEN_AMOUNT,
            PAYMENT_AMOUNT
        );
        curve.setLiquidityManager(address(manager));

        sale.mint(address(curve), TOKEN_AMOUNT);
        payment.mint(address(curve), PAYMENT_AMOUNT);
    }

    function testSuccessfulMigrationCreatesPairAndLocksLP() public {
        curve.setGraduated(true);
        manager.approveCurve(address(curve));

        (uint256 tokenAmount, uint256 paymentAmount) =
            manager.migrate(address(curve));

        assertEq(tokenAmount, TOKEN_AMOUNT);
        assertEq(paymentAmount, PAYMENT_AMOUNT);
        assertTrue(curve.reservesMigrated());

        address pair = dexFactory.getPair(address(sale), address(payment));
        assertTrue(pair != address(0));
        assertEq(sale.registeredPair(), pair);

        LiquidityManager.Migration memory migration =
            manager.getMigration(address(curve));

        assertTrue(migration.completed);
        assertEq(migration.pair, pair);
        assertGt(migration.lpTokenAmount, 0);
        assertFalse(migration.lpBurned);
        assertEq(migration.lockId, 1);

        (address lockedPair, uint256 lockedAmount, address lockedBeneficiary, uint256 unlockTime) =
            locker.locks(1);

        assertEq(lockedPair, pair);
        assertEq(lockedAmount, migration.lpTokenAmount);
        assertEq(lockedBeneficiary, beneficiary);
        assertEq(unlockTime, block.timestamp + 30 days);
        assertEq(IERC20(pair).balanceOf(address(locker)), migration.lpTokenAmount);
    }

    function testCannotMigrateUnapprovedCurve() public {
        curve.setGraduated(true);

        vm.expectRevert(LiquidityManager.CurveNotApproved.selector);
        manager.migrate(address(curve));
    }

    function testCannotMigrateBeforeGraduation() public {
        manager.approveCurve(address(curve));

        vm.expectRevert(LiquidityManager.CurveNotGraduated.selector);
        manager.migrate(address(curve));
    }

    function testCannotMigrateTwice() public {
        curve.setGraduated(true);
        manager.approveCurve(address(curve));
        manager.migrate(address(curve));

        vm.expectRevert(LiquidityManager.AlreadyMigrated.selector);
        manager.migrate(address(curve));
    }

    function testNonOwnerCannotApproveCurve() public {
        vm.prank(address(0xBAD));
        vm.expectRevert(LiquidityManager.NotOwner.selector);
        manager.approveCurve(address(curve));
    }

    function testBurnLPConfigurationBurnsLiquidityTokens() public {
        LiquidityManager burnManager = new LiquidityManager();
        burnManager.configureDex(
            address(router),
            address(dexFactory),
            address(0),
            100,
            0,
            address(0),
            true
        );

        MockGraduatedCurve burnCurve = new MockGraduatedCurve(
            IERC20(address(sale)),
            IERC20(address(payment)),
            TOKEN_AMOUNT,
            PAYMENT_AMOUNT
        );
        burnCurve.setLiquidityManager(address(burnManager));
        sale.mint(address(burnCurve), TOKEN_AMOUNT);
        payment.mint(address(burnCurve), PAYMENT_AMOUNT);
        burnCurve.setGraduated(true);
        burnManager.approveCurve(address(burnCurve));

        burnManager.migrate(address(burnCurve));

        LiquidityManager.Migration memory migration =
            burnManager.getMigration(address(burnCurve));

        assertTrue(migration.completed);
        assertTrue(migration.lpBurned);
        assertEq(migration.lockId, 0);
        assertEq(
            IERC20(migration.pair).balanceOf(burnManager.DEAD_ADDRESS()),
            migration.lpTokenAmount
        );
    }

    function testRevokeCurvePreventsMigration() public {
        curve.setGraduated(true);
        manager.approveCurve(address(curve));
        manager.revokeCurve(address(curve));

        vm.expectRevert(LiquidityManager.CurveNotApproved.selector);
        manager.migrate(address(curve));
    }
}
