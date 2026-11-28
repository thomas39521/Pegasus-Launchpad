// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {LaunchToken} from "../../src/LaunchToken.sol";
import {BondingCurve} from "../../src/BondingCurve.sol";

contract BondingCurveHandler {
    IERC20 public immutable paymentToken;
    LaunchToken public immutable launchToken;
    BondingCurve public immutable curve;

    uint256 public buyCalls;
    uint256 public successfulBuys;

    uint256 public sellCalls;
    uint256 public successfulSells;

    uint256 public paymentDonationCalls;
    uint256 public successfulPaymentDonations;

    uint256 public saleTokenDonationCalls;
    uint256 public successfulSaleTokenDonations;

    uint256 public totalPaymentSpent;
    uint256 public totalPaymentReceived;

    uint256 public totalTokensBought;
    uint256 public totalTokensSold;

    uint256 public highestPaymentReserve;
    uint256 public lowestPaymentReserve;

    uint256 public highestTokenReserve;
    uint256 public lowestTokenReserve;

    constructor(
        BondingCurve curve_,
        LaunchToken launchToken_,
        IERC20 paymentToken_
    ) {
        curve = curve_;
        launchToken = launchToken_;
        paymentToken = paymentToken_;

        highestPaymentReserve =
            curve_.paymentTokenReserve();

        lowestPaymentReserve =
            curve_.paymentTokenReserve();

        highestTokenReserve =
            curve_.saleTokenReserve();

        lowestTokenReserve =
            curve_.saleTokenReserve();
    }

    function buy(uint256 paymentAmount) external {
        buyCalls++;

        if (!_tradingActive()) {
            return;
        }

        paymentAmount = _bound(
            paymentAmount,
            1e6,
            5_000e6
        );

        uint256 balance =
            paymentToken.balanceOf(
                address(this)
            );

        if (balance < paymentAmount) {
            return;
        }

        uint256 tokenBefore =
            launchToken.balanceOf(
                address(this)
            );

        uint256 paymentBefore =
            paymentToken.balanceOf(
                address(this)
            );

        paymentToken.approve(
            address(curve),
            paymentAmount
        );

        try curve.buy(
            paymentAmount,
            0
        ) returns (
            uint256 tokenAmountReceived
        ) {
            successfulBuys++;

            uint256 tokenAfter =
                launchToken.balanceOf(
                    address(this)
                );

            uint256 paymentAfter =
                paymentToken.balanceOf(
                    address(this)
                );

            uint256 actualTokensReceived =
                tokenAfter - tokenBefore;

            uint256 actualPaymentSpent =
                paymentBefore - paymentAfter;

            totalTokensBought +=
                actualTokensReceived;

            totalPaymentSpent +=
                actualPaymentSpent;

            assert(
                actualTokensReceived ==
                tokenAmountReceived
            );

            _recordReserves();
        } catch {}
    }

    function sell(uint256 tokenAmount) external {
        sellCalls++;

        if (!_tradingActive()) {
            return;
        }

        tokenAmount = _bound(
            tokenAmount,
            1 ether,
            1_000 ether
        );

        uint256 balance =
            launchToken.balanceOf(
                address(this)
            );

        if (balance < tokenAmount) {
            return;
        }

        uint256 tokenBefore =
            launchToken.balanceOf(
                address(this)
            );

        uint256 paymentBefore =
            paymentToken.balanceOf(
                address(this)
            );

        launchToken.approve(
            address(curve),
            tokenAmount
        );

        try curve.sell(
            tokenAmount,
            0
        ) returns (
            uint256 paymentAmount
        ) {
            successfulSells++;

            uint256 tokenAfter =
                launchToken.balanceOf(
                    address(this)
                );

            uint256 paymentAfter =
                paymentToken.balanceOf(
                    address(this)
                );

            uint256 actualTokensSpent =
                tokenBefore - tokenAfter;

            uint256 actualPaymentReceived =
                paymentAfter - paymentBefore;

            totalTokensSold +=
                actualTokensSpent;

            totalPaymentReceived +=
                actualPaymentReceived;

            assert(
                actualTokensSpent ==
                tokenAmount
            );

            assert(
                actualPaymentReceived ==
                paymentAmount
            );

            _recordReserves();
        } catch {}
    }

    function donatePayment(uint256 amount) external {
        paymentDonationCalls++;

        if (curve.reservesMigrated()) {
            return;
        }

        amount = _bound(
            amount,
            1e6,
            1_000e6
        );

        uint256 balance =
            paymentToken.balanceOf(
                address(this)
            );

        if (balance < amount) {
            return;
        }

        try paymentToken.transfer(
            address(curve),
            amount
        ) returns (
            bool success
        ) {
            if (success) {
                successfulPaymentDonations++;
            }
        } catch {}
    }

    function donateSaleToken(uint256 amount) external {
        saleTokenDonationCalls++;

        if (curve.reservesMigrated()) {
            return;
        }

        amount = _bound(
            amount,
            1 ether,
            1_000 ether
        );

        uint256 balance =
            launchToken.balanceOf(
                address(this)
            );

        if (balance < amount) {
            return;
        }

        try launchToken.transfer(
            address(curve),
            amount
        ) returns (
            bool success
        ) {
            if (success) {
                successfulSaleTokenDonations++;
            }
        } catch {}
    }

    function _tradingActive()
        internal
        view
        returns (bool)
    {
        return
            curve.initialized() &&
            !curve.graduated() &&
            !curve.reservesMigrated();
    }

    function _recordReserves() internal {
        uint256 paymentReserve =
            curve.paymentTokenReserve();

        uint256 tokenReserve =
            curve.saleTokenReserve();

        if (paymentReserve > highestPaymentReserve) {
            highestPaymentReserve =
                paymentReserve;
        }

        if (paymentReserve < lowestPaymentReserve) {
            lowestPaymentReserve =
                paymentReserve;
        }

        if (tokenReserve > highestTokenReserve) {
            highestTokenReserve =
                tokenReserve;
        }

        if (tokenReserve < lowestTokenReserve) {
            lowestTokenReserve =
                tokenReserve;
        }
    }

    function _bound(
        uint256 value,
        uint256 min,
        uint256 max
    )
        internal
        pure
        returns (uint256)
    {
        return
            min +
            (
                value %
                (max - min + 1)
            );
    }
}
