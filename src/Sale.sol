
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract Sale is ReentrancyGuard {
    using SafeERC20 for IERC20;

    IERC20 public immutable saleToken;
    IERC20 public immutable paymentToken;

    address public immutable owner;

    uint256 public immutable pricePerToken;
    uint256 public immutable saleTokenUnit;

    uint256 public immutable startTime;
    uint256 public immutable endTime;

    uint256 public immutable minPurchase;
    uint256 public immutable maxPurchasePerWallet;
    uint256 public immutable maxTokensForSale;

    uint256 public totalTokensSold;
    uint256 public totalPaymentCollected;
    uint256 public saleTokenInventory;

    bool public saleActive = true;
    bool public cancelled;

    mapping(address => uint256) public purchasedBy;

    event SaleFunded(
        uint256 amount
    );

    event TokensPurchased(
        address indexed buyer,
        uint256 tokenAmount,
        uint256 paymentAmount
    );

    event SaleStatusUpdated(
        bool active
    );

    event SaleCancelled();

    event ProceedsWithdrawn(
        address indexed recipient,
        uint256 amount
    );

    event UnsoldTokensWithdrawn(
        address indexed recipient,
        uint256 amount
    );

    error NotOwner();
    error ZeroAddress();
    error InvalidPrice();
    error InvalidTimeRange();
    error InvalidPurchaseLimits();
    error InvalidSaleAllocation();
    error InvalidTokenDecimals();
    error SaleNotStarted();
    error SaleEnded();
    error SaleNotActive();
    error SaleCancelledError();
    error InvalidAmount();
    error BelowMinimumPurchase();
    error AboveMaximumPurchase();
    error WalletLimitExceeded();
    error SaleAllocationExceeded();
    error InsufficientInventory();
    error PaymentCalculationZero();
    error BalanceMismatch();
    error CannotWithdrawUnsoldTokens();
    error AlreadyCancelled();

    constructor(
        address saleToken_,
        address paymentToken_,
        uint256 pricePerToken_,
        uint256 startTime_,
        uint256 endTime_,
        uint256 minPurchase_,
        uint256 maxPurchasePerWallet_,
        uint256 maxTokensForSale_
    ) {
        if (
            saleToken_ == address(0) ||
            paymentToken_ == address(0)
        ) {
            revert ZeroAddress();
        }

        if (saleToken_ == paymentToken_) {
            revert InvalidSaleAllocation();
        }

        if (pricePerToken_ == 0) {
            revert InvalidPrice();
        }

        if (
            startTime_ >= endTime_ ||
            endTime_ <= block.timestamp
        ) {
            revert InvalidTimeRange();
        }

        if (
            minPurchase_ == 0 ||
            maxPurchasePerWallet_ < minPurchase_
        ) {
            revert InvalidPurchaseLimits();
        }

        if (maxTokensForSale_ == 0) {
            revert InvalidSaleAllocation();
        }

        uint8 tokenDecimals =
            IERC20Metadata(saleToken_).decimals();

        if (tokenDecimals > 77) {
            revert InvalidTokenDecimals();
        }

        saleToken = IERC20(saleToken_);
        paymentToken = IERC20(paymentToken_);

        owner = msg.sender;

        pricePerToken = pricePerToken_;
        saleTokenUnit = 10 ** uint256(tokenDecimals);

        startTime = startTime_;
        endTime = endTime_;

        minPurchase = minPurchase_;
        maxPurchasePerWallet = maxPurchasePerWallet_;
        maxTokensForSale = maxTokensForSale_;
    }

    modifier onlyOwner() {
        if (msg.sender != owner) {
            revert NotOwner();
        }

        _;
    }

    // FUNDING

    function fund(
        uint256 amount
    ) external onlyOwner nonReentrant {
        if (amount == 0) {
            revert InvalidAmount();
        }

        if (block.timestamp >= startTime) {
            revert SaleNotStarted();
        }

        if (saleTokenInventory + amount > maxTokensForSale) {
            revert SaleAllocationExceeded();
        }

        uint256 balanceBefore =
            saleToken.balanceOf(address(this));

        saleToken.safeTransferFrom(
            msg.sender,
            address(this),
            amount
        );

        uint256 balanceAfter =
            saleToken.balanceOf(address(this));

        uint256 received =
            balanceAfter - balanceBefore;

        if (received != amount) {
            revert BalanceMismatch();
        }

        saleTokenInventory += received;

        emit SaleFunded(received);
    }

    // PURCHASE

    function buy(
        uint256 tokenAmount
    ) external nonReentrant {
        if (cancelled) {
            revert SaleCancelledError();
        }

        if (!saleActive) {
            revert SaleNotActive();
        }

        if (block.timestamp < startTime) {
            revert SaleNotStarted();
        }

        if (block.timestamp >= endTime) {
            revert SaleEnded();
        }

        if (tokenAmount == 0) {
            revert InvalidAmount();
        }

        if (tokenAmount < minPurchase) {
            revert BelowMinimumPurchase();
        }

        if (tokenAmount > maxPurchasePerWallet) {
            revert AboveMaximumPurchase();
        }

        if (
            purchasedBy[msg.sender] + tokenAmount >
            maxPurchasePerWallet
        ) {
            revert WalletLimitExceeded();
        }

        if (
            totalTokensSold + tokenAmount >
            maxTokensForSale
        ) {
            revert SaleAllocationExceeded();
        }

        if (tokenAmount > saleTokenInventory) {
            revert InsufficientInventory();
        }

        uint256 paymentAmount = Math.mulDiv(
            tokenAmount,
            pricePerToken,
            saleTokenUnit,
            Math.Rounding.Ceil
        );

        if (paymentAmount == 0) {
            revert PaymentCalculationZero();
        }

        // Effects before external token calls.
        purchasedBy[msg.sender] += tokenAmount;
        totalTokensSold += tokenAmount;
        totalPaymentCollected += paymentAmount;
        saleTokenInventory -= tokenAmount;

        // Collect payment.
        uint256 paymentBalanceBefore =
            paymentToken.balanceOf(address(this));

        paymentToken.safeTransferFrom(
            msg.sender,
            address(this),
            paymentAmount
        );

        uint256 paymentBalanceAfter =
            paymentToken.balanceOf(address(this));

        if (
            paymentBalanceAfter - paymentBalanceBefore !=
            paymentAmount
        ) {
            revert BalanceMismatch();
        }

        // Transfer sale tokens.
        uint256 buyerBalanceBefore =
            saleToken.balanceOf(msg.sender);

        uint256 saleBalanceBefore =
            saleToken.balanceOf(address(this));

        saleToken.safeTransfer(
            msg.sender,
            tokenAmount
        );

        uint256 buyerBalanceAfter =
            saleToken.balanceOf(msg.sender);

        uint256 saleBalanceAfter =
            saleToken.balanceOf(address(this));

        if (
            buyerBalanceAfter - buyerBalanceBefore !=
            tokenAmount
        ) {
            revert BalanceMismatch();
        }

        if (
            saleBalanceBefore - saleBalanceAfter !=
            tokenAmount
        ) {
            revert BalanceMismatch();
        }

        emit TokensPurchased(
            msg.sender,
            tokenAmount,
            paymentAmount
        );
    }

    // SALE CONTROL

    function setSaleActive(
        bool active
    ) external onlyOwner {
        if (cancelled && active) {
            revert SaleCancelledError();
        }

        saleActive = active;

        emit SaleStatusUpdated(active);
    }

    function cancelSale() external onlyOwner {
        if (cancelled) {
            revert AlreadyCancelled();
        }

        cancelled = true;
        saleActive = false;

        emit SaleCancelled();
    }

    // WITHDRAWALS

    function withdrawProceeds(
        address recipient
    ) external onlyOwner nonReentrant {
        if (recipient == address(0)) {
            revert ZeroAddress();
        }

        uint256 amount =
            paymentToken.balanceOf(address(this));

        if (amount == 0) {
            revert InvalidAmount();
        }

        paymentToken.safeTransfer(
            recipient,
            amount
        );

        emit ProceedsWithdrawn(
            recipient,
            amount
        );
    }

    function withdrawUnsoldTokens(
        address recipient
    ) external onlyOwner nonReentrant {
        if (recipient == address(0)) {
            revert ZeroAddress();
        }

        if (
            block.timestamp < endTime &&
            !cancelled
        ) {
            revert CannotWithdrawUnsoldTokens();
        }

        uint256 amount = saleTokenInventory;

        if (amount == 0) {
            revert InvalidAmount();
        }

        saleTokenInventory = 0;

        saleToken.safeTransfer(
            recipient,
            amount
        );

        emit UnsoldTokensWithdrawn(
            recipient,
            amount
        );
    }

    // QUOTATION

    function calculatePayment(
        uint256 tokenAmount
    ) external view returns (uint256) {
        if (tokenAmount == 0) {
            revert InvalidAmount();
        }

        return Math.mulDiv(
            tokenAmount,
            pricePerToken,
            saleTokenUnit,
            Math.Rounding.Ceil
        );
    }

    function remainingTokens()
        external
        view
        returns (uint256)
    {
        return saleTokenInventory;
    }

    function hasSaleEnded()
        external
        view
        returns (bool)
    {
        return block.timestamp >= endTime || cancelled;
    }
}
