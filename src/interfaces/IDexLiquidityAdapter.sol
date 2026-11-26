// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IDexLiquidityAdapter {
    function addLiquidity(
        address token,
        address paymentToken,
        uint256 tokenAmount,
        uint256 paymentAmount
    )
        external
        returns (
            uint256 tokenUsed,
            uint256 paymentUsed,
            uint256 liquidityReceived
        );

    function lpToken()
        external
        view
        returns (address);
}