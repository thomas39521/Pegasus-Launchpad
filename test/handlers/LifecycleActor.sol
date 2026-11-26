// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BondingCurve} from "../../src/BondingCurve.sol";

contract LifecycleActor {
    BondingCurve public immutable curve;

    constructor(BondingCurve curve_) {
        curve = curve_;
    }

    function migrate() external {
        curve.migrateReserves();
    }
}