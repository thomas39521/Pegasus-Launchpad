// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";

import {LaunchpadFactory} from "../src/LaunchpadFactory.sol";

contract DeployMainnetFactory is Script {
    error UnsupportedChainId(uint256 chainId);
    error InvalidPaymentToken(address paymentToken);

    function run() external returns (LaunchpadFactory factory) {
        if (block.chainid != 1) {
            revert UnsupportedChainId(block.chainid);
        }

        address paymentToken = vm.envAddress("PAYMENT_TOKEN_ADDRESS");
        if (paymentToken == address(0) || paymentToken.code.length == 0) {
            revert InvalidPaymentToken(paymentToken);
        }

        vm.startBroadcast();
        factory = new LaunchpadFactory(paymentToken);
        vm.stopBroadcast();
    }
}
