// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";
import {LaunchpadFactory} from "../src/LaunchpadFactory.sol";

contract Deploy is Script {
    function run() external returns (MockUSDC usdc, LaunchpadFactory factory) {
        vm.startBroadcast();
        usdc = new MockUSDC();
        factory = new LaunchpadFactory(address(usdc));
        vm.stopBroadcast();
    }
}
