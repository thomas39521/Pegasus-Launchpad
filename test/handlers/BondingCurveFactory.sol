// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BondingCurve} from "../../src/BondingCurve.sol";

contract BondingCurveFactory {
    function deploy(
        address saleToken,
        address paymentToken,
        uint256 feeBps,
        uint256 graduationTarget
    ) external returns (BondingCurve curve) {
        curve = new BondingCurve(
            saleToken,
            paymentToken,
            feeBps,
            graduationTarget
        );
    }
}