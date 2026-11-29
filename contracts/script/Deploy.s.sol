
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";

import {MockUSDC} from "../src/mocks/MockUSDC.sol";
import {LaunchToken} from "../src/LaunchToken.sol";

contract Deploy is Script {
    function run()
        external
        returns (
            MockUSDC usdc,
            LaunchToken launchToken
        )
    {
        vm.startBroadcast();

        // For this standalone local deployment,
        // the deployer acts as creator, treasury,
        // liquidity receiver, and factory.
        address deployer = msg.sender;

        address creator = deployer;
        address treasury = deployer;
        address liquidityReceiver = deployer;
        address factory = deployer;

        // Deploy mock payment token.
        usdc = new MockUSDC();

        // Deploy launch token.
        launchToken = new LaunchToken(
            "Example Token",
            "EXM",
            100_000_000 ether,

            // Addresses
            creator,
            treasury,
            liquidityReceiver,
            factory,

            // Buy / sell tax
            200, // 2% buy tax
            300, // 3% sell tax

            // Tax distribution
            5_000, // 50% creator
            2_000, // 20% treasury
            2_000, // 20% liquidity
            1_000  // 10% burn
        );

        vm.stopBroadcast();
    }
}
