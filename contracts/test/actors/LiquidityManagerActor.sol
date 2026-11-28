// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BondingCurve} from "../../src/BondingCurve.sol";

contract LiquidityManagerActor {
    BondingCurve public immutable curve;

    uint256 public migrateCalls;
    uint256 public successfulMigrations;

    uint256 public lastSaleTokenAmount;
    uint256 public lastPaymentTokenAmount;

    constructor(BondingCurve curve_) {
        curve = curve_;
    }

    function migrate() external {
        migrateCalls++;

        if (!curve.initialized()) {
            return;
        }

        if (!curve.graduated()) {
            return;
        }

        if (curve.reservesMigrated()) {
            return;
        }

        try curve.migrateReserves() returns (
            uint256 saleTokenAmount,
            uint256 paymentTokenAmount
        ) {
            successfulMigrations++;

            lastSaleTokenAmount = saleTokenAmount;
            lastPaymentTokenAmount = paymentTokenAmount;
        } catch {}
    }
}