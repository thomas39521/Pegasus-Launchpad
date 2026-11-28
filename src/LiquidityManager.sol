
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

import {
    IUniswapV2Factory,
    IUniswapV2Pair,
    IUniswapV2Router
} from "./interfaces/IUniswapV2.sol";

interface IBondingCurveMigration {
    function saleToken() external view returns (IERC20);
    function paymentToken() external view returns (IERC20);
    function graduated() external view returns (bool);
    function reservesMigrated() external view returns (bool);

    function migrateReserves()
        external
        returns (uint256 tokenAmount, uint256 paymentAmount);
}

interface ILiquidityLocker {
    function lock(
        address lpToken,
        uint256 amount,
        address beneficiary,
        uint256 unlockTime
    ) external returns (uint256 lockId);
}

interface ILaunchTokenPairRegistration {
    function registerTradingVenue(address venue) external;
}

contract LiquidityManager is ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 public constant BPS = 10_000;
    uint256 public constant MAX_SLIPPAGE_BPS = 1_000;

    address public immutable owner;

    address public router;
    address public factory;
    address public locker;
    address public lpBeneficiary;

    uint256 public maxSlippageBps;
    uint256 public lpLockDuration;

    bool public burnLP;
    bool public dexConfigured;

    address public constant DEAD_ADDRESS =
        0x000000000000000000000000000000000000dEaD;

    struct Migration {
        address bondingCurve;
        address saleToken;
        address paymentToken;
        address pair;
        uint256 saleTokenAmount;
        uint256 paymentTokenAmount;
        uint256 saleTokenUsed;
        uint256 paymentTokenUsed;
        uint256 lpTokenAmount;
        uint256 migratedAt;
        uint256 lockId;
        bool completed;
        bool lpBurned;
    }

    mapping(address => bool) public approvedCurves;
    mapping(address => Migration) public migrations;

    event CurveApproved(address indexed bondingCurve);
    event CurveRevoked(address indexed bondingCurve);

    event DexConfigured(
        address indexed router,
        address indexed factory,
        address indexed locker
    );

    event LiquidityMigrated(
        address indexed bondingCurve,
        address indexed pair,
        uint256 saleTokenAmount,
        uint256 paymentTokenAmount,
        uint256 lpTokenAmount
    );

    event LPTokenLocked(
        address indexed bondingCurve,
        uint256 indexed lockId,
        address indexed beneficiary,
        uint256 unlockTime
    );

    event LPTokenBurned(
        address indexed bondingCurve,
        address indexed pair,
        uint256 amount
    );

    error NotOwner();
    error ZeroAddress();
    error CurveNotApproved();
    error CurveNotGraduated();
    error AlreadyMigrated();
    error InvalidMigrationAmount();
    error BalanceMismatch();
    error DexAlreadyConfigured();
    error DexNotConfigured();
    error InvalidDexConfiguration();
    error InvalidSlippage();
    error InvalidLPConfiguration();
    error PairVerificationFailed();
    error RouterReturnedInvalidAmounts();
    error NoLPTokensReceived();

    constructor() {
        owner = msg.sender;
    }

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    // ------------------------------------------------------------
    // CONFIGURATION
    // ------------------------------------------------------------

    function configureDex(
        address router_,
        address factory_,
        address locker_,
        uint256 maxSlippageBps_,
        uint256 lpLockDuration_,
        address lpBeneficiary_,
        bool burnLP_
    ) external onlyOwner {
        if (dexConfigured) revert DexAlreadyConfigured();

        if (
            router_ == address(0) ||
            factory_ == address(0)
        ) revert ZeroAddress();

        if (
            router_.code.length == 0 ||
            factory_.code.length == 0
        ) revert InvalidDexConfiguration();

        if (IUniswapV2Router(router_).factory() != factory_) {
            revert InvalidDexConfiguration();
        }

        if (maxSlippageBps_ > MAX_SLIPPAGE_BPS) {
            revert InvalidSlippage();
        }

        if (burnLP_) {
            if (locker_ != address(0)) {
                revert InvalidLPConfiguration();
            }
        } else {
            if (
                locker_ == address(0) ||
                locker_.code.length == 0 ||
                lpBeneficiary_ == address(0) ||
                lpLockDuration_ == 0
            ) {
                revert InvalidLPConfiguration();
            }
        }

        router = router_;
        factory = factory_;
        locker = locker_;

        maxSlippageBps = maxSlippageBps_;
        lpLockDuration = lpLockDuration_;
        lpBeneficiary = lpBeneficiary_;

        burnLP = burnLP_;
        dexConfigured = true;

        emit DexConfigured(router_, factory_, locker_);
    }

    function approveCurve(
        address bondingCurve
    ) external onlyOwner {
        if (bondingCurve == address(0)) revert ZeroAddress();

        approvedCurves[bondingCurve] = true;
        emit CurveApproved(bondingCurve);
    }

    function revokeCurve(
        address bondingCurve
    ) external onlyOwner {
        if (bondingCurve == address(0)) revert ZeroAddress();

        approvedCurves[bondingCurve] = false;
        emit CurveRevoked(bondingCurve);
    }

    // ------------------------------------------------------------
    // MIGRATION
    // ------------------------------------------------------------

    function migrate(
        address bondingCurve
    )
        external
        nonReentrant
        returns (
            uint256 saleTokenAmount,
            uint256 paymentTokenAmount
        )
    {
        if (!dexConfigured) revert DexNotConfigured();
        if (!approvedCurves[bondingCurve]) revert CurveNotApproved();
        if (migrations[bondingCurve].completed) revert AlreadyMigrated();

        IBondingCurveMigration curve =
            IBondingCurveMigration(bondingCurve);

        if (!curve.graduated()) revert CurveNotGraduated();
        if (curve.reservesMigrated()) revert AlreadyMigrated();

        IERC20 token = curve.saleToken();
        IERC20 payment = curve.paymentToken();

        if (
            address(token) == address(0) ||
            address(payment) == address(0) ||
            address(token) == address(payment)
        ) revert InvalidMigrationAmount();

        uint256 tokenBefore = token.balanceOf(address(this));
        uint256 paymentBefore = payment.balanceOf(address(this));

        (saleTokenAmount, paymentTokenAmount) =
            curve.migrateReserves();

        uint256 tokenAfter = token.balanceOf(address(this));
        uint256 paymentAfter = payment.balanceOf(address(this));

        if (
            tokenAfter < tokenBefore ||
            paymentAfter < paymentBefore
        ) revert BalanceMismatch();

        uint256 actualTokenReceived = tokenAfter - tokenBefore;
        uint256 actualPaymentReceived = paymentAfter - paymentBefore;

        if (
            actualTokenReceived != saleTokenAmount ||
            actualPaymentReceived != paymentTokenAmount
        ) revert BalanceMismatch();

        if (
            saleTokenAmount == 0 ||
            paymentTokenAmount == 0
        ) revert InvalidMigrationAmount();

        address pair = _getOrCreateVerifiedPair(
            address(token),
            address(payment)
        );

        // Register the verified pair before adding liquidity.
        // This exempts manager -> pair from the launch token's sell tax.
        ILaunchTokenPairRegistration(address(token))
            .registerTradingVenue(pair);

        (
            uint256 tokenUsed,
            uint256 paymentUsed,
            uint256 liquidity
        ) = _addLiquidity(
            token,
            payment,
            saleTokenAmount,
            paymentTokenAmount
        );

        if (liquidity == 0) revert NoLPTokensReceived();

        uint256 lockId;

        if (burnLP) {
            IERC20(pair).safeTransfer(DEAD_ADDRESS, liquidity);

            emit LPTokenBurned(
                bondingCurve,
                pair,
                liquidity
            );
        } else {
            lockId = _lockLPTokens(
                bondingCurve,
                pair,
                liquidity
            );
        }

        migrations[bondingCurve] = Migration({
            bondingCurve: bondingCurve,
            saleToken: address(token),
            paymentToken: address(payment),
            pair: pair,
            saleTokenAmount: saleTokenAmount,
            paymentTokenAmount: paymentTokenAmount,
            saleTokenUsed: tokenUsed,
            paymentTokenUsed: paymentUsed,
            lpTokenAmount: liquidity,
            migratedAt: block.timestamp,
            lockId: lockId,
            completed: true,
            lpBurned: burnLP
        });

        emit LiquidityMigrated(
            bondingCurve,
            pair,
            saleTokenAmount,
            paymentTokenAmount,
            liquidity
        );
    }

    // ------------------------------------------------------------
    // PAIR VERIFICATION
    // ------------------------------------------------------------

    function _getOrCreateVerifiedPair(
        address tokenA,
        address tokenB
    ) internal returns (address pair) {
        IUniswapV2Factory dexFactory =
            IUniswapV2Factory(factory);

        pair = dexFactory.getPair(tokenA, tokenB);

        if (pair == address(0)) {
            pair = dexFactory.createPair(tokenA, tokenB);
        }

        if (
            pair == address(0) ||
            pair.code.length == 0
        ) revert PairVerificationFailed();

        IUniswapV2Pair dexPair = IUniswapV2Pair(pair);

        if (
            dexPair.factory() != factory ||
            dexFactory.getPair(tokenA, tokenB) != pair
        ) revert PairVerificationFailed();

        address token0 = dexPair.token0();
        address token1 = dexPair.token1();

        bool correctTokens =
            (token0 == tokenA && token1 == tokenB) ||
            (token0 == tokenB && token1 == tokenA);

        if (!correctTokens) revert PairVerificationFailed();
    }

    // ------------------------------------------------------------
    // ADD LIQUIDITY
    // ------------------------------------------------------------

    function _addLiquidity(
        IERC20 token,
        IERC20 payment,
        uint256 tokenAmount,
        uint256 paymentAmount
    )
        internal
        returns (
            uint256 tokenUsed,
            uint256 paymentUsed,
            uint256 liquidity
        )
    {
        address pairAddress = IUniswapV2Factory(factory).getPair(
            address(token),
            address(payment)
        );

        if (pairAddress == address(0)) {
            revert PairVerificationFailed();
        }

        // Calculate the amounts the V2 router is expected to use.
        // For an existing pool, this respects its current reserve ratio.
        (uint256 expectedToken, uint256 expectedPayment) =
            _calculateOptimalAmounts(
                pairAddress,
                address(token),
                tokenAmount,
                paymentAmount
            );

        uint256 tokenMinimum = Math.mulDiv(
            expectedToken,
            BPS - maxSlippageBps,
            BPS
        );

        uint256 paymentMinimum = Math.mulDiv(
            expectedPayment,
            BPS - maxSlippageBps,
            BPS
        );

        token.forceApprove(router, tokenAmount);
        payment.forceApprove(router, paymentAmount);

        uint256 lpBefore =
            IERC20(pairAddress).balanceOf(address(this));

        (
            tokenUsed,
            paymentUsed,
            liquidity
        ) = IUniswapV2Router(router).addLiquidity(
            address(token),
            address(payment),
            tokenAmount,
            paymentAmount,
            tokenMinimum,
            paymentMinimum,
            address(this),
            block.timestamp + 15 minutes
        );

        // Clear approvals after the external call.
        token.forceApprove(router, 0);
        payment.forceApprove(router, 0);

        if (
            tokenUsed < tokenMinimum ||
            paymentUsed < paymentMinimum ||
            tokenUsed > tokenAmount ||
            paymentUsed > paymentAmount
        ) {
            revert RouterReturnedInvalidAmounts();
        }

        uint256 lpAfter =
            IERC20(pairAddress).balanceOf(address(this));

        if (
            lpAfter < lpBefore ||
            lpAfter - lpBefore != liquidity
        ) {
            revert BalanceMismatch();
        }
    }

    function _calculateOptimalAmounts(
        address pairAddress,
        address tokenAddress,
        uint256 tokenAmountDesired,
        uint256 paymentAmountDesired
    )
        internal
        view
        returns (
            uint256 tokenAmountExpected,
            uint256 paymentAmountExpected
        )
    {
        IUniswapV2Pair pair = IUniswapV2Pair(pairAddress);

        (
            uint112 reserve0,
            uint112 reserve1,

        ) = pair.getReserves();

        // A newly-created pair has no reserve ratio to preserve.
        if (reserve0 == 0 && reserve1 == 0) {
            return (tokenAmountDesired, paymentAmountDesired);
        }

        // A partially initialized pair is invalid for this calculation.
        if (reserve0 == 0 || reserve1 == 0) {
            revert PairVerificationFailed();
        }

        uint256 reserveToken;
        uint256 reservePayment;

        if (pair.token0() == tokenAddress) {
            reserveToken = uint256(reserve0);
            reservePayment = uint256(reserve1);
        } else {
            reserveToken = uint256(reserve1);
            reservePayment = uint256(reserve0);
        }

        // First try supplying all desired sale tokens and the matching
        // amount of payment tokens.
        uint256 paymentOptimal = Math.mulDiv(
            tokenAmountDesired,
            reservePayment,
            reserveToken
        );

        if (paymentOptimal <= paymentAmountDesired) {
            return (tokenAmountDesired, paymentOptimal);
        }

        // Otherwise supply all desired payment tokens and the matching
        // amount of sale tokens.
        uint256 tokenOptimal = Math.mulDiv(
            paymentAmountDesired,
            reserveToken,
            reservePayment
        );

        if (tokenOptimal > tokenAmountDesired) {
            revert RouterReturnedInvalidAmounts();
        }

        return (tokenOptimal, paymentAmountDesired);
    }

    // ------------------------------------------------------------
    // LP TOKEN LOCKING
    // ------------------------------------------------------------

    function _lockLPTokens(
        address bondingCurve,
        address pair,
        uint256 liquidity
    ) internal returns (uint256 lockId) {
        IERC20 lpToken = IERC20(pair);

        lpToken.forceApprove(locker, liquidity);

        uint256 unlockTime = block.timestamp + lpLockDuration;

        lockId = ILiquidityLocker(locker).lock(
            pair,
            liquidity,
            lpBeneficiary,
            unlockTime
        );

        lpToken.forceApprove(locker, 0);

        emit LPTokenLocked(
            bondingCurve,
            lockId,
            lpBeneficiary,
            unlockTime
        );
    }

    // ------------------------------------------------------------
    // VIEW FUNCTIONS
    // ------------------------------------------------------------

    function getMigration(
        address bondingCurve
    ) external view returns (Migration memory) {
        return migrations[bondingCurve];
    }

    function getBalances(
        address token,
        address payment
    )
        external
        view
        returns (
            uint256 tokenBalance,
            uint256 paymentBalance
        )
    {
        tokenBalance = IERC20(token).balanceOf(address(this));
        paymentBalance = IERC20(payment).balanceOf(address(this));
    }
}
