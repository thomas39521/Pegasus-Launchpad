// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {
    ERC20
} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract MockLPToken is ERC20 {
    address public immutable minter;

    error NotMinter();

    constructor()
        ERC20("Mock Liquidity Provider Token", "mLP")
    {
        minter = msg.sender;
    }

    function mint(
        address to,
        uint256 amount
    )
        external
    {
        if (msg.sender != minter) {
            revert NotMinter();
        }

        _mint(to, amount);
    }
}