// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MockV2Pair} from "./MockV2Pair.sol";

/// @notice Minimal factory compatible with the project's IUniswapV2Factory.
contract MockV2Factory {
    mapping(address => mapping(address => address)) public getPair;
    address[] public allPairs;
    address public router;

    error IdenticalAddresses();
    error ZeroAddress();
    error PairExists();

    function setRouter(address router_) external {
        if (router_ == address(0)) revert ZeroAddress();
        if (router != address(0)) revert PairExists();
        router = router_;
    }

    function createPair(address tokenA, address tokenB)
        external
        returns (address pair)
    {
        if (tokenA == tokenB) revert IdenticalAddresses();
        if (tokenA == address(0) || tokenB == address(0)) revert ZeroAddress();
        (address token0, address token1) = tokenA < tokenB
            ? (tokenA, tokenB)
            : (tokenB, tokenA);
        if (getPair[token0][token1] != address(0)) revert PairExists();

        pair = address(new MockV2Pair(token0, token1));
        getPair[token0][token1] = pair;
        getPair[token1][token0] = pair;
        allPairs.push(pair);
    }

    function allPairsLength() external view returns (uint256) {
        return allPairs.length;
    }
}
