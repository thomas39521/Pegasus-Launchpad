// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {
    Math
} from "@openzeppelin/contracts/utils/math/Math.sol";

contract AllocationManager {

    using Math for uint256;

    address public immutable owner;

    address public sale;

    uint256 public immutable allocationPool;

    uint256 public totalRequested;

    bool public finalized;

    mapping(address => uint256) public requested;

    mapping(address => uint256) public allocation;

    address[] public participants;

    mapping(address => bool) private hasParticipated;

    event SaleSet(
        address indexed sale
    );

    event RequestUpdated(
        address indexed user,
        uint256 previousAmount,
        uint256 newAmount
    );

    event AllocationFinalized(
        address indexed user,
        uint256 requestedAmount,
        uint256 allocatedAmount
    );

    event Finalized(
        uint256 totalRequested,
        uint256 allocationPool
    );

    error NotOwner();
    error NotSale();
    error AlreadyFinalized();
    error ZeroAddress();
    error ZeroAmount();
    error NoRequests();
    error SaleAlreadySet();

    constructor(
        uint256 allocationPool_
    ) {
        if (allocationPool_ == 0) {
            revert ZeroAmount();
        }

        owner = msg.sender;

        allocationPool =
            allocationPool_;
    }

    modifier onlyOwner() {
        if (msg.sender != owner) {
            revert NotOwner();
        }

        _;
    }

    modifier onlySale() {
        if (msg.sender != sale) {
            revert NotSale();
        }

        _;
    }

    function setSale(
        address sale_
    )
        external
        onlyOwner
    {
        if (sale_ == address(0)) {
            revert ZeroAddress();
        }

        if (sale != address(0)) {
            revert SaleAlreadySet();
        }

        sale = sale_;

        emit SaleSet(sale_);
    }

    function recordRequest(
        address user,
        uint256 newAmount
    )
        external
        onlySale
    {
        if (finalized) {
            revert AlreadyFinalized();
        }

        if (user == address(0)) {
            revert ZeroAddress();
        }

        if (newAmount == 0) {
            revert ZeroAmount();
        }

        uint256 previousAmount =
            requested[user];

        if (!hasParticipated[user]) {
            hasParticipated[user] = true;

            participants.push(user);
        }

        totalRequested =
            totalRequested
            - previousAmount
            + newAmount;

        requested[user] =
            newAmount;

        emit RequestUpdated(
            user,
            previousAmount,
            newAmount
        );
    }

    function finalize()
        external
        onlyOwner
    {
        _finalize();
    }

    function finalizeFromSale()
        external
        onlySale
    {
        _finalize();
    }

    function _finalize()
        internal
    {
        if (finalized) {
            revert AlreadyFinalized();
        }

        if (totalRequested == 0) {
            revert NoRequests();
        }

        finalized = true;

        for (
            uint256 i = 0;
            i < participants.length;
            i++
        ) {
            address user =
                participants[i];

            uint256 userRequest =
                requested[user];

            uint256 userAllocation;

            if (
                totalRequested <=
                allocationPool
            ) {
                userAllocation =
                    userRequest;
            } else {
                userAllocation =
                    Math.mulDiv(
                        userRequest,
                        allocationPool,
                        totalRequested
                    );
            }

            allocation[user] =
                userAllocation;

            emit AllocationFinalized(
                user,
                userRequest,
                userAllocation
            );
        }

        emit Finalized(
            totalRequested,
            allocationPool
        );
    }

    function getParticipantCount()
        external
        view
        returns (uint256)
    {
        return participants.length;
    }

    function getParticipant(
        uint256 index
    )
        external
        view
        returns (address)
    {
        return participants[index];
    }

    function getAllocation(
        address user
    )
        external
        view
        returns (uint256)
    {
        return allocation[user];
    }

    function getRemainingUnallocated()
        external
        view
        returns (uint256)
    {
        if (!finalized) {
            return allocationPool;
        }

        uint256 allocatedTotal;

        for (
            uint256 i = 0;
            i < participants.length;
            i++
        ) {
            allocatedTotal +=
                allocation[
                    participants[i]
                ];
        }

        return
            allocationPool -
            allocatedTotal;
    }
}