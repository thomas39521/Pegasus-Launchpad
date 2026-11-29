// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";

import {LaunchpadFactory} from "../src/LaunchpadFactory.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";

contract DeployLaunchpad is Script {
    error UnsupportedChainId(uint256 chainId);

    function run() external returns (MockUSDC paymentToken, LaunchpadFactory factory) {
        if (block.chainid != 31337 && block.chainid != 11155111) {
            revert UnsupportedChainId(block.chainid);
        }

        vm.startBroadcast();

        paymentToken = new MockUSDC();
        factory = new LaunchpadFactory(address(paymentToken));

        vm.stopBroadcast();
    }
}
