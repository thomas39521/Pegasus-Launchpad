// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BondingCurve} from "../../src/BondingCurve.sol";

contract OwnerActor {
    BondingCurve public immutable curve;

    constructor(BondingCurve curve_) {
        curve = curve_;
    }

    function graduate() external {
        curve.graduate();
    }
}

