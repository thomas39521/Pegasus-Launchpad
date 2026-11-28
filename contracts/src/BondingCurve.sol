
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

interface ILaunchTokenTax {
    function buyTaxBps() external view returns (uint256);
    function sellTaxBps() external view returns (uint256);
}

contract BondingCurve is ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 public constant BPS = 10_000;
    uint256 public constant MAX_FEE_BPS = 1_000;

    IERC20 public immutable saleToken;
    IERC20 public immutable paymentToken;

    address public immutable owner;

    uint256 public immutable feeBps;
    uint256 public immutable graduationTarget;

    uint256 public saleTokenReserve;
    uint256 public paymentTokenReserve;

    bool public initialized;
    bool public graduated;
    bool public reservesMigrated;

    address public liquidityManager;

    event Initialized(
        uint256 saleTokenAmount,
        uint256 paymentTokenAmount
    );

    event LiquidityManagerUpdated(
        address indexed liquidityManager
    );

    event Bought(
        address indexed buyer,
        uint256 paymentAmount,
        uint256 grossTokenAmount,
        uint256 tokenTaxAmount,
        uint256 tokenAmountReceived,
        uint256 feeAmount
    );

    event Sold(
        address indexed seller,
        uint256 grossTokenAmount,
        uint256 netTokenAmount,
        uint256 paymentAmount,
        uint256 feeAmount
    );

    event Graduated(
        uint256 saleTokenReserve,
        uint256 paymentTokenReserve
    );

    event ReservesMigrated(
        address indexed recipient,
        uint256 saleTokenAmount,
        uint256 paymentTokenAmount
    );

    error NotOwner();
    error NotLiquidityManager();
    error ZeroAddress();
    error InvalidFee();
    error InvalidReserve();
    error InvalidGraduationTarget();
    error AlreadyInitialized();
    error NotInitialized();
    error AlreadyGraduated();
    error AmountZero();
    error ZeroOutput();
    error InsufficientTokenReserve();
    error InsufficientPaymentReserve();
    error SlippageExceeded();
    error GraduationTargetNotReached();
    error InvalidTokenTax();
    error TokenBalanceMismatch();
    error LiquidityManagerAlreadySet();
    error ReservesAlreadyMigrated();
    error GraduationRequired();

    constructor(
        address saleToken_,
        address paymentToken_,
        uint256 feeBps_,
        uint256 graduationTarget_
    ) {
        if (
            saleToken_ == address(0) ||
            paymentToken_ == address(0)
        ) {
            revert ZeroAddress();
        }

        if (saleToken_ == paymentToken_) {
            revert InvalidReserve();
        }

        if (feeBps_ > MAX_FEE_BPS) {
            revert InvalidFee();
        }

        if (graduationTarget_ == 0) {
            revert InvalidGraduationTarget();
        }

        saleToken = IERC20(saleToken_);
        paymentToken = IERC20(paymentToken_);

        owner = msg.sender;
        feeBps = feeBps_;
        graduationTarget = graduationTarget_;
    }

    modifier onlyOwner() {
        if (msg.sender != owner) {
            revert NotOwner();
        }

        _;
    }

    modifier onlyLiquidityManager() {
        if (msg.sender != liquidityManager) {
            revert NotLiquidityManager();
        }

        _;
    }

    function setLiquidityManager(
        address liquidityManager_
    ) external onlyOwner {
        if (liquidityManager_ == address(0)) {
            revert ZeroAddress();
        }

        if (liquidityManager != address(0)) {
            revert LiquidityManagerAlreadySet();
        }

        liquidityManager = liquidityManager_;

        emit LiquidityManagerUpdated(liquidityManager_);
    }

    function initialize(
        uint256 saleTokenAmount,
        uint256 paymentTokenAmount
    ) external onlyOwner nonReentrant {
        if (initialized) {
            revert AlreadyInitialized();
        }

        if (
            saleTokenAmount == 0 ||
            paymentTokenAmount == 0
        ) {
            revert InvalidReserve();
        }

        if (paymentTokenAmount >= graduationTarget) {
            revert InvalidGraduationTarget();
        }

        uint256 tokenBalanceBefore =
            saleToken.balanceOf(address(this));

        uint256 paymentBalanceBefore =
            paymentToken.balanceOf(address(this));

        saleToken.safeTransferFrom(
            msg.sender,
            address(this),
            saleTokenAmount
        );

        paymentToken.safeTransferFrom(
            msg.sender,
            address(this),
            paymentTokenAmount
        );

        uint256 tokenBalanceAfter =
            saleToken.balanceOf(address(this));

        uint256 paymentBalanceAfter =
            paymentToken.balanceOf(address(this));

        uint256 actualTokenReceived =
            tokenBalanceAfter - tokenBalanceBefore;

        uint256 actualPaymentReceived =
            paymentBalanceAfter - paymentBalanceBefore;

        if (
            actualTokenReceived != saleTokenAmount ||
            actualPaymentReceived != paymentTokenAmount
        ) {
            revert TokenBalanceMismatch();
        }

        saleTokenReserve = actualTokenReceived;
        paymentTokenReserve = actualPaymentReceived;

        initialized = true;

        emit Initialized(
            actualTokenReceived,
            actualPaymentReceived
        );
    }

    // BUY

    function buy(
        uint256 paymentAmount,
        uint256 minimumTokenAmount
    )
        external
        nonReentrant
        returns (uint256 tokenAmountReceived)
    {
        if (!initialized) {
            revert NotInitialized();
        }

        if (graduated) {
            revert AlreadyGraduated();
        }

        if (paymentAmount == 0) {
            revert AmountZero();
        }

        uint256 grossTokenAmount =
            _getGrossTokenAmount(paymentAmount);

        if (grossTokenAmount == 0) {
            revert ZeroOutput();
        }

        if (grossTokenAmount >= saleTokenReserve) {
            revert InsufficientTokenReserve();
        }

        uint256 tokenTaxAmount =
            _calculateBuyTax(grossTokenAmount);

        tokenAmountReceived =
            grossTokenAmount - tokenTaxAmount;

        if (tokenAmountReceived == 0) {
            revert ZeroOutput();
        }

        if (tokenAmountReceived < minimumTokenAmount) {
            revert SlippageExceeded();
        }

        uint256 feeAmount = Math.mulDiv(
            paymentAmount,
            feeBps,
            BPS
        );

        uint256 tokenBalanceBefore =
            saleToken.balanceOf(address(this));

        uint256 paymentBalanceBefore =
            paymentToken.balanceOf(address(this));

        paymentToken.safeTransferFrom(
            msg.sender,
            address(this),
            paymentAmount
        );

        saleToken.safeTransfer(
            msg.sender,
            grossTokenAmount
        );

        uint256 tokenBalanceAfter =
            saleToken.balanceOf(address(this));

        uint256 paymentBalanceAfter =
            paymentToken.balanceOf(address(this));

        uint256 actualTokenDecrease =
            tokenBalanceBefore - tokenBalanceAfter;

        uint256 actualPaymentIncrease =
            paymentBalanceAfter - paymentBalanceBefore;

        if (
            actualTokenDecrease != grossTokenAmount ||
            actualPaymentIncrease != paymentAmount
        ) {
            revert TokenBalanceMismatch();
        }

        saleTokenReserve -= actualTokenDecrease;
        paymentTokenReserve += actualPaymentIncrease;

        emit Bought(
            msg.sender,
            paymentAmount,
            grossTokenAmount,
            tokenTaxAmount,
            tokenAmountReceived,
            feeAmount
        );

        if (paymentTokenReserve >= graduationTarget) {
            graduated = true;

            emit Graduated(
                saleTokenReserve,
                paymentTokenReserve
            );
        }
    }

    // SELL

    function sell(
        uint256 grossTokenAmount,
        uint256 minimumPaymentAmount
    )
        external
        nonReentrant
        returns (uint256 paymentAmount)
    {
        if (!initialized) {
            revert NotInitialized();
        }

        if (graduated) {
            revert AlreadyGraduated();
        }

        if (grossTokenAmount == 0) {
            revert AmountZero();
        }

        uint256 netTokenAmount =
            _calculateSellNetAmount(grossTokenAmount);

        if (netTokenAmount == 0) {
            revert ZeroOutput();
        }

        paymentAmount =
            _getPaymentAmountForSell(netTokenAmount);

        if (paymentAmount == 0) {
            revert ZeroOutput();
        }

        if (paymentAmount < minimumPaymentAmount) {
            revert SlippageExceeded();
        }

        if (paymentAmount >= paymentTokenReserve) {
            revert InsufficientPaymentReserve();
        }

        uint256 feeAmount = Math.mulDiv(
            netTokenAmount,
            feeBps,
            BPS
        );

        uint256 tokenBalanceBefore =
            saleToken.balanceOf(address(this));

        uint256 paymentBalanceBefore =
            paymentToken.balanceOf(address(this));

        saleToken.safeTransferFrom(
            msg.sender,
            address(this),
            grossTokenAmount
        );

        uint256 tokenBalanceAfter =
            saleToken.balanceOf(address(this));

        uint256 actualTokenIncrease =
            tokenBalanceAfter - tokenBalanceBefore;

        if (actualTokenIncrease != netTokenAmount) {
            revert TokenBalanceMismatch();
        }

        paymentToken.safeTransfer(
            msg.sender,
            paymentAmount
        );

        uint256 paymentBalanceAfter =
            paymentToken.balanceOf(address(this));

        uint256 actualPaymentDecrease =
            paymentBalanceBefore - paymentBalanceAfter;

        if (actualPaymentDecrease != paymentAmount) {
            revert TokenBalanceMismatch();
        }

        saleTokenReserve += actualTokenIncrease;
        paymentTokenReserve -= actualPaymentDecrease;

        emit Sold(
            msg.sender,
            grossTokenAmount,
            netTokenAmount,
            paymentAmount,
            feeAmount
        );
    }

    // GRADUATION

    function graduate() external onlyOwner {
        if (!initialized) {
            revert NotInitialized();
        }

        if (graduated) {
            revert AlreadyGraduated();
        }

        if (paymentTokenReserve < graduationTarget) {
            revert GraduationTargetNotReached();
        }

        graduated = true;

        emit Graduated(
            saleTokenReserve,
            paymentTokenReserve
        );
    }

    // RESERVE MIGRATION

    function migrateReserves()
        external
        onlyLiquidityManager
        nonReentrant
        returns (
            uint256 tokenAmount,
            uint256 paymentAmount
        )
    {
        if (!initialized) {
            revert NotInitialized();
        }

        if (!graduated) {
            revert GraduationRequired();
        }

        if (reservesMigrated) {
            revert ReservesAlreadyMigrated();
        }

        tokenAmount = saleTokenReserve;
        paymentAmount = paymentTokenReserve;

        if (
            tokenAmount == 0 ||
            paymentAmount == 0
        ) {
            revert InvalidReserve();
        }

        // Update state before external token transfers.
        reservesMigrated = true;

        saleTokenReserve = 0;
        paymentTokenReserve = 0;

        saleToken.safeTransfer(
            liquidityManager,
            tokenAmount
        );

        paymentToken.safeTransfer(
            liquidityManager,
            paymentAmount
        );

        emit ReservesMigrated(
            liquidityManager,
            tokenAmount,
            paymentAmount
        );
    }

    // QUOTE FUNCTIONS

    function getAmountOutBuy(
        uint256 paymentAmount
    )
        public
        view
        returns (uint256 tokenAmountReceived)
    {
        if (!initialized) {
            revert NotInitialized();
        }

        if (paymentAmount == 0) {
            revert AmountZero();
        }

        uint256 grossTokenAmount =
            _getGrossTokenAmount(paymentAmount);

        uint256 tokenTaxAmount =
            _calculateBuyTax(grossTokenAmount);

        tokenAmountReceived =
            grossTokenAmount - tokenTaxAmount;
    }

    function getAmountOutSell(
        uint256 grossTokenAmount
    )
        public
        view
        returns (uint256 paymentAmount)
    {
        if (!initialized) {
            revert NotInitialized();
        }

        if (grossTokenAmount == 0) {
            revert AmountZero();
        }

        uint256 netTokenAmount =
            _calculateSellNetAmount(grossTokenAmount);

        paymentAmount =
            _getPaymentAmountForSell(netTokenAmount);
    }

    // INTERNAL PRICING

    function _getGrossTokenAmount(
        uint256 paymentAmount
    ) internal view returns (uint256) {
        uint256 effectivePayment = Math.mulDiv(
            paymentAmount,
            BPS - feeBps,
            BPS
        );

        // The full payment amount enters the reserve.
        // Only the fee-adjusted amount determines output.
        uint256 denominator =
            paymentTokenReserve + paymentAmount;

        return Math.mulDiv(
            saleTokenReserve,
            effectivePayment,
            denominator
        );
    }

    function _getPaymentAmountForSell(
        uint256 netTokenAmount
    ) internal view returns (uint256) {
        uint256 effectiveToken = Math.mulDiv(
            netTokenAmount,
            BPS - feeBps,
            BPS
        );

        // The full net token amount enters the reserve.
        // Only the fee-adjusted amount determines output.
        uint256 denominator =
            saleTokenReserve + netTokenAmount;

        return Math.mulDiv(
            paymentTokenReserve,
            effectiveToken,
            denominator
        );
    }

    function _calculateBuyTax(
        uint256 grossTokenAmount
    ) internal view returns (uint256) {
        uint256 taxBps =
            ILaunchTokenTax(address(saleToken)).buyTaxBps();

        if (taxBps > BPS) {
            revert InvalidTokenTax();
        }

        return Math.mulDiv(
            grossTokenAmount,
            taxBps,
            BPS
        );
    }

    function _calculateSellNetAmount(
        uint256 grossTokenAmount
    ) internal view returns (uint256) {
        uint256 taxBps =
            ILaunchTokenTax(address(saleToken)).sellTaxBps();

        if (taxBps > BPS) {
            revert InvalidTokenTax();
        }

        uint256 taxAmount = Math.mulDiv(
            grossTokenAmount,
            taxBps,
            BPS
        );

        return grossTokenAmount - taxAmount;
    }

    // INFORMATION

    function spotPrice() external view returns (uint256) {
        if (!initialized) {
            revert NotInitialized();
        }

        if (saleTokenReserve == 0) {
            revert InvalidReserve();
        }

        return Math.mulDiv(
            paymentTokenReserve,
            1e18,
            saleTokenReserve
        );
    }

    function tokenBalance() external view returns (uint256) {
        return saleToken.balanceOf(address(this));
    }

    function paymentBalance() external view returns (uint256) {
        return paymentToken.balanceOf(address(this));
    }

    function currentK() external view returns (uint256) {
        return saleTokenReserve * paymentTokenReserve;
    }
}
