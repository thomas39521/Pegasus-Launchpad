
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract Treasury is ReentrancyGuard {
    using SafeERC20 for IERC20;

    IERC20 public immutable paymentToken;

    address public immutable owner;

    uint256 public maxWithdrawalPerTransaction;

    mapping(address => bool) public operators;
    mapping(address => bool) public approvedRecipients;

    uint256 public totalDeposited;
    uint256 public totalWithdrawn;

    event Deposited(
        address indexed depositor,
        uint256 amount
    );

    event Withdrawn(
        address indexed recipient,
        address indexed operator,
        uint256 amount
    );

    event OperatorUpdated(
        address indexed operator,
        bool authorized
    );

    event RecipientUpdated(
        address indexed recipient,
        bool approved
    );

    event WithdrawalLimitUpdated(
        uint256 oldLimit,
        uint256 newLimit
    );

    error NotOwner();
    error NotAuthorized();
    error ZeroAddress();
    error InvalidAmount();
    error RecipientNotApproved();
    error WithdrawalLimitExceeded();
    error InsufficientBalance();
    error BalanceMismatch();

    constructor(
        address paymentToken_,
        uint256 initialWithdrawalLimit_
    ) {
        if (paymentToken_ == address(0)) {
            revert ZeroAddress();
        }

        if (initialWithdrawalLimit_ == 0) {
            revert InvalidAmount();
        }

        if (paymentToken_.code.length == 0) {
            revert ZeroAddress();
        }

        paymentToken = IERC20(paymentToken_);
        owner = msg.sender;

        maxWithdrawalPerTransaction =
            initialWithdrawalLimit_;
    }

    modifier onlyOwner() {
        if (msg.sender != owner) {
            revert NotOwner();
        }

        _;
    }

    modifier onlyAuthorized() {
        if (
            msg.sender != owner &&
            !operators[msg.sender]
        ) {
            revert NotAuthorized();
        }

        _;
    }

    // =============================================================
    // DEPOSIT
    // =============================================================

    function deposit(
        uint256 amount
    ) external nonReentrant {
        if (amount == 0) {
            revert InvalidAmount();
        }

        uint256 balanceBefore =
            paymentToken.balanceOf(address(this));

        paymentToken.safeTransferFrom(
            msg.sender,
            address(this),
            amount
        );

        uint256 balanceAfter =
            paymentToken.balanceOf(address(this));

        uint256 received =
            balanceAfter - balanceBefore;

        if (received != amount) {
            revert BalanceMismatch();
        }

        totalDeposited += received;

        emit Deposited(
            msg.sender,
            received
        );
    }

    // =============================================================
    // WITHDRAW
    // =============================================================

    function withdraw(
        address recipient,
        uint256 amount
    ) external onlyAuthorized nonReentrant {
        if (recipient == address(0)) {
            revert ZeroAddress();
        }

        if (!approvedRecipients[recipient]) {
            revert RecipientNotApproved();
        }

        if (amount == 0) {
            revert InvalidAmount();
        }

        if (amount > maxWithdrawalPerTransaction) {
            revert WithdrawalLimitExceeded();
        }

        uint256 balanceBefore =
            paymentToken.balanceOf(address(this));

        if (amount > balanceBefore) {
            revert InsufficientBalance();
        }

        paymentToken.safeTransfer(
            recipient,
            amount
        );

        uint256 balanceAfter =
            paymentToken.balanceOf(address(this));

        if (balanceBefore - balanceAfter != amount) {
            revert BalanceMismatch();
        }

        totalWithdrawn += amount;

        emit Withdrawn(
            recipient,
            msg.sender,
            amount
        );
    }

    // =============================================================
    // OPERATOR MANAGEMENT
    // =============================================================

    function setOperator(
        address operator,
        bool authorized
    ) external onlyOwner {
        if (operator == address(0)) {
            revert ZeroAddress();
        }

        operators[operator] = authorized;

        emit OperatorUpdated(
            operator,
            authorized
        );
    }

    // =============================================================
    // RECIPIENT MANAGEMENT
    // =============================================================

    function setApprovedRecipient(
        address recipient,
        bool approved
    ) external onlyOwner {
        if (recipient == address(0)) {
            revert ZeroAddress();
        }

        approvedRecipients[recipient] = approved;

        emit RecipientUpdated(
            recipient,
            approved
        );
    }

    // =============================================================
    // WITHDRAWAL LIMIT MANAGEMENT
    // =============================================================

    function setWithdrawalLimit(
        uint256 newLimit
    ) external onlyOwner {
        _setWithdrawalLimit(newLimit);
    }

    function setMaxWithdrawalPerTransaction(
        uint256 newLimit
    ) external onlyOwner {
        _setWithdrawalLimit(newLimit);
    }

    function _setWithdrawalLimit(
        uint256 newLimit
    ) internal {
        if (newLimit == 0) {
            revert InvalidAmount();
        }

        uint256 oldLimit =
            maxWithdrawalPerTransaction;

        maxWithdrawalPerTransaction = newLimit;

        emit WithdrawalLimitUpdated(
            oldLimit,
            newLimit
        );
    }

    // =============================================================
    // INFORMATION
    // =============================================================

    function treasuryBalance()
        external
        view
        returns (uint256)
    {
        return paymentToken.balanceOf(address(this));
    }

    function availableWithdrawal()
        external
        view
        returns (uint256)
    {
        uint256 balance =
            paymentToken.balanceOf(address(this));

        uint256 limit =
            maxWithdrawalPerTransaction;

        return balance < limit ? balance : limit;
    }
}
