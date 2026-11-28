
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract MockUSDC is ERC20 {
    uint8 private constant USDC_DECIMALS = 6;

    constructor() ERC20("Mock USD Coin", "mUSDC") {
        _mint(
            msg.sender,
            1_000_000_000 * 10 ** USDC_DECIMALS
        );
    }

    function decimals() public pure override returns (uint8) {
        return USDC_DECIMALS;
    }

    // Test-only minting function.
    function mint(
        address to,
        uint256 amount
    ) external {
        _mint(to, amount);
    }
}
