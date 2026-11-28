
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract Allocation is ReentrancyGuard {
    using SafeERC20 for IERC20;

    IERC20 public immutable saleToken;

    address public immutable owner;

    uint256 public totalAllocated;
    uint256 public totalClaimed;
    uint256 public availableInventory;

    bool public allocationsFinalized;

    struct UserAllocation {
        uint256 totalAmount;
        uint256 claimedAmount;
        bool exists;
    }

    mapping(address => UserAllocation) public allocations;

    event Funded(uint256 amount);

    event AllocationCreated(
        address indexed account,
        uint256 amount
    );

    event AllocationUpdated(
        address indexed account,
        uint256 oldAmount,
        uint256 newAmount
    );

    event AllocationFinalized();

    event TokensClaimed(
        address indexed account,
        uint256 amount
    );

    event UnallocatedTokensWithdrawn(
        address indexed recipient,
        uint256 amount
    );

    error NotOwner();
    error ZeroAddress();
    error InvalidAmount();
    error InsufficientInventory();
    error AllocationAlreadyExists();
    error AllocationDoesNotExist();
    error AllocationAlreadyFinalized();
    error AllocationNotFinalized();
    error NothingToClaim();
    error CannotReduceBelowClaimed();
    error BalanceMismatch();
    error InvalidWithdrawal();

    constructor(address saleToken_) {
        if (saleToken_ == address(0)) {
            revert ZeroAddress();
        }

        saleToken = IERC20(saleToken_);
        owner = msg.sender;
    }

    modifier onlyOwner() {
        if (msg.sender != owner) {
            revert NotOwner();
        }

        _;
    }

    // FUNDING

    function fund(
        uint256 amount
    ) external onlyOwner nonReentrant {
        if (allocationsFinalized) {
            revert AllocationAlreadyFinalized();
        }

        if (amount == 0) {
            revert InvalidAmount();
        }

        uint256 balanceBefore =
            saleToken.balanceOf(address(this));

        saleToken.safeTransferFrom(
            msg.sender,
            address(this),
            amount
        );

        uint256 balanceAfter =
            saleToken.balanceOf(address(this));

        uint256 received =
            balanceAfter - balanceBefore;

        if (received != amount) {
            revert BalanceMismatch();
        }

        availableInventory += received;

        emit Funded(received);
    }

    // CREATE ALLOCATIONS

    function createAllocation(
        address account,
        uint256 amount
    ) external onlyOwner {
        if (allocationsFinalized) {
            revert AllocationAlreadyFinalized();
        }

        if (account == address(0)) {
            revert ZeroAddress();
        }

        if (amount == 0) {
            revert InvalidAmount();
        }

        if (allocations[account].exists) {
            revert AllocationAlreadyExists();
        }

        if (amount > availableInventory) {
            revert InsufficientInventory();
        }

        allocations[account] = UserAllocation({
            totalAmount: amount,
            claimedAmount: 0,
            exists: true
        });

        availableInventory -= amount;
        totalAllocated += amount;

        emit AllocationCreated(
            account,
            amount
        );
    }

    // UPDATE ALLOCATIONS

    function updateAllocation(
        address account,
        uint256 newAmount
    ) external onlyOwner {
        if (allocationsFinalized) {
            revert AllocationAlreadyFinalized();
        }

        if (account == address(0)) {
            revert ZeroAddress();
        }

        UserAllocation storage allocation =
            allocations[account];

        if (!allocation.exists) {
            revert AllocationDoesNotExist();
        }

        if (newAmount < allocation.claimedAmount) {
            revert CannotReduceBelowClaimed();
        }

        uint256 oldAmount = allocation.totalAmount;

        if (newAmount > oldAmount) {
            uint256 increase = newAmount - oldAmount;

            if (increase > availableInventory) {
                revert InsufficientInventory();
            }

            availableInventory -= increase;
        } else if (newAmount < oldAmount) {
            uint256 decrease = oldAmount - newAmount;

            availableInventory += decrease;
        }

        allocation.totalAmount = newAmount;

        totalAllocated =
            totalAllocated - oldAmount + newAmount;

        emit AllocationUpdated(
            account,
            oldAmount,
            newAmount
        );
    }

    // FINALIZE

    function finalizeAllocations()
        external
        onlyOwner
    {
        if (allocationsFinalized) {
            revert AllocationAlreadyFinalized();
        }

        allocationsFinalized = true;

        emit AllocationFinalized();
    }

    // CLAIM

    function claim() external nonReentrant {
        if (!allocationsFinalized) {
            revert AllocationNotFinalized();
        }

        UserAllocation storage allocation =
            allocations[msg.sender];

        if (!allocation.exists) {
            revert AllocationDoesNotExist();
        }

        uint256 amountToClaim =
            allocation.totalAmount -
            allocation.claimedAmount;

        if (amountToClaim == 0) {
            revert NothingToClaim();
        }

        allocation.claimedAmount += amountToClaim;

        totalClaimed += amountToClaim;

        saleToken.safeTransfer(
            msg.sender,
            amountToClaim
        );

        emit TokensClaimed(
            msg.sender,
            amountToClaim
        );
    }

    // WITHDRAW UNUSED INVENTORY

    function withdrawUnallocatedTokens(
        address recipient
    )
        external
        onlyOwner
        nonReentrant
    {
        if (!allocationsFinalized) {
            revert AllocationNotFinalized();
        }

        if (recipient == address(0)) {
            revert ZeroAddress();
        }

        uint256 amount = availableInventory;

        if (amount == 0) {
            revert InvalidWithdrawal();
        }

        availableInventory = 0;

        saleToken.safeTransfer(
            recipient,
            amount
        );

        emit UnallocatedTokensWithdrawn(
            recipient,
            amount
        );
    }

    // INFORMATION

    function getAllocation(
        address account
    ) external view returns (UserAllocation memory) {
        return allocations[account];
    }

    function claimableAmount(
        address account
    ) external view returns (uint256) {
        if (!allocationsFinalized) {
            return 0;
        }

        UserAllocation memory allocation =
            allocations[account];

        if (!allocation.exists) {
            return 0;
        }

        return
            allocation.totalAmount -
            allocation.claimedAmount;
    }

    function remainingInventory()
        external
        view
        returns (uint256)
    {
        return availableInventory;
    }
}
