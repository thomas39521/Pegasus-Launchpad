
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

interface IBondingCurveMigration {
    function saleToken() external view returns (IERC20);

    function paymentToken() external view returns (IERC20);

    function graduated() external view returns (bool);

    function reservesMigrated() external view returns (bool);

    function migrateReserves()
        external
        returns (
            uint256 tokenAmount,
            uint256 paymentAmount
        );
}

contract LiquidityManager {
    using SafeERC20 for IERC20;

    address public immutable owner;

    struct Migration {
        address bondingCurve;
        address saleToken;
        address paymentToken;

        uint256 saleTokenAmount;
        uint256 paymentTokenAmount;

        uint256 migratedAt;

        bool completed;
    }

    mapping(address => bool) public approvedCurves;

    mapping(address => Migration) public migrations;

    event CurveApproved(
        address indexed bondingCurve
    );

    event CurveRevoked(
        address indexed bondingCurve
    );

    event LiquidityMigrated(
        address indexed bondingCurve,
        address indexed saleToken,
        address indexed paymentToken,
        uint256 saleTokenAmount,
        uint256 paymentTokenAmount
    );

    error NotOwner();
    error ZeroAddress();
    error CurveNotApproved();
    error CurveNotGraduated();
    error AlreadyMigrated();
    error InvalidMigrationAmount();
    error BalanceMismatch();

    constructor() {
        owner = msg.sender;
    }

    modifier onlyOwner() {
        if (msg.sender != owner) {
            revert NotOwner();
        }

        _;
    }

    function approveCurve(
        address bondingCurve
    ) external onlyOwner {
        if (bondingCurve == address(0)) {
            revert ZeroAddress();
        }

        approvedCurves[bondingCurve] = true;

        emit CurveApproved(bondingCurve);
    }

    function revokeCurve(
        address bondingCurve
    ) external onlyOwner {
        if (bondingCurve == address(0)) {
            revert ZeroAddress();
        }

        approvedCurves[bondingCurve] = false;

        emit CurveRevoked(bondingCurve);
    }

    function migrate(
        address bondingCurve
    )
        external
        returns (
            uint256 saleTokenAmount,
            uint256 paymentTokenAmount
        )
    {
        if (!approvedCurves[bondingCurve]) {
            revert CurveNotApproved();
        }

        IBondingCurveMigration curve =
            IBondingCurveMigration(bondingCurve);

        if (!curve.graduated()) {
            revert CurveNotGraduated();
        }

        if (
            curve.reservesMigrated() ||
            migrations[bondingCurve].completed
        ) {
            revert AlreadyMigrated();
        }

        IERC20 token = curve.saleToken();
        IERC20 payment = curve.paymentToken();

        uint256 tokenBalanceBefore =
            token.balanceOf(address(this));

        uint256 paymentBalanceBefore =
            payment.balanceOf(address(this));

        // The manager is configured as the curve's
        // liquidity manager, so this call is authorized.
        (
            saleTokenAmount,
            paymentTokenAmount
        ) = curve.migrateReserves();

        uint256 tokenBalanceAfter =
            token.balanceOf(address(this));

        uint256 paymentBalanceAfter =
            payment.balanceOf(address(this));

        uint256 actualTokenReceived =
            tokenBalanceAfter - tokenBalanceBefore;

        uint256 actualPaymentReceived =
            paymentBalanceAfter - paymentBalanceBefore;

        if (
            actualTokenReceived != saleTokenAmount ||
            actualPaymentReceived != paymentTokenAmount
        ) {
            revert BalanceMismatch();
        }

        if (
            saleTokenAmount == 0 ||
            paymentTokenAmount == 0
        ) {
            revert InvalidMigrationAmount();
        }

        migrations[bondingCurve] = Migration({
            bondingCurve: bondingCurve,
            saleToken: address(token),
            paymentToken: address(payment),
            saleTokenAmount: saleTokenAmount,
            paymentTokenAmount: paymentTokenAmount,
            migratedAt: block.timestamp,
            completed: true
        });

        emit LiquidityMigrated(
            bondingCurve,
            address(token),
            address(payment),
            saleTokenAmount,
            paymentTokenAmount
        );
    }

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
        tokenBalance =
            IERC20(token).balanceOf(address(this));

        paymentBalance =
            IERC20(payment).balanceOf(address(this));
    }
}
