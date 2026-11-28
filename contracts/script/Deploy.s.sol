// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {Script} from "forge-std/Script.sol";
import {LaunchpadFactory} from "../src/LaunchpadFactory.sol";
contract Deploy is Script { function run() external returns(LaunchpadFactory factory){vm.startBroadcast();factory=new LaunchpadFactory(address(0));vm.stopBroadcast();} }
