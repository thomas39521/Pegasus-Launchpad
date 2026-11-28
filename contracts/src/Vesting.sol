
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

contract Vesting is ReentrancyGuard {
    using SafeERC20 for IERC20;

    IERC20 public immutable vestingToken;
    address public immutable owner;

    uint256 public totalFunded;
    uint256 public totalAllocated;
    uint256 public totalClaimed;
    uint256 public scheduleCount;

    struct VestingSchedule {
        address beneficiary;
        uint256 totalAmount;
        uint256 claimedAmount;
        uint256 startTime;
        uint256 cliffDuration;
        uint256 vestingDuration;
        uint256 tgeUnlockBps;
        uint256 revokedVestedAmount;
        bool revocable;
        bool revoked;
        bool exists;
    }

    mapping(uint256 => VestingSchedule) public schedules;

    mapping(address => uint256[]) private beneficiarySchedules;

    event Funded(uint256 amount);

    event VestingScheduleCreated(
        uint256 indexed scheduleId,
        address indexed beneficiary,
        uint256 totalAmount
    );

    event TokensClaimed(
        uint256 indexed scheduleId,
        address indexed beneficiary,
        uint256 amount
    );

    event ScheduleRevoked(
        uint256 indexed scheduleId,
        uint256 vestedAmount,
        uint256 returnedAmount
    );

    event UnallocatedTokensWithdrawn(
        address indexed recipient,
        uint256 amount
    );

    error NotOwner();
    error ZeroAddress();
    error InvalidAmount();
    error InvalidSchedule();
    error InvalidTGEUnlock();
    error InsufficientInventory();
    error ScheduleDoesNotExist();
    error NotBeneficiary();
    error NothingToClaim();
    error ScheduleNotRevocable();
    error ScheduleAlreadyRevoked();
    error BalanceMismatch();
    error NoUnallocatedTokens();

    constructor(address vestingToken_) {
        if (vestingToken_ == address(0)) {
            revert ZeroAddress();
        }

        vestingToken = IERC20(vestingToken_);
        owner = msg.sender;
    }

    modifier onlyOwner() {
        if (msg.sender != owner) {
            revert NotOwner();
        }
        _;
    }

    function fund(
        uint256 amount
    ) external onlyOwner nonReentrant {
        if (amount == 0) {
            revert InvalidAmount();
        }

        uint256 balanceBefore =
            vestingToken.balanceOf(address(this));

        vestingToken.safeTransferFrom(
            msg.sender,
            address(this),
            amount
        );

        uint256 received =
            vestingToken.balanceOf(address(this)) -
            balanceBefore;

        if (received != amount) {
            revert BalanceMismatch();
        }

        totalFunded += received;

        emit Funded(received);
    }

    function createVestingSchedule(
        address beneficiary,
        uint256 totalAmount,
        uint256 startTime,
        uint256 cliffDuration,
        uint256 vestingDuration,
        uint256 tgeUnlockBps,
        bool revocable
    )
        external
        onlyOwner
        returns (uint256 scheduleId)
    {
        if (beneficiary == address(0)) {
            revert ZeroAddress();
        }

        if (totalAmount == 0) {
            revert InvalidAmount();
        }

        if (
            startTime == 0 ||
            vestingDuration == 0 ||
            cliffDuration > vestingDuration ||
            startTime + cliffDuration < startTime ||
            startTime + vestingDuration < startTime
        ) {
            revert InvalidSchedule();
        }

        if (tgeUnlockBps > 10_000) {
            revert InvalidTGEUnlock();
        }

        if (totalAllocated + totalAmount > totalFunded) {
            revert InsufficientInventory();
        }

        scheduleId = scheduleCount++;

        schedules[scheduleId] = VestingSchedule({
            beneficiary: beneficiary,
            totalAmount: totalAmount,
            claimedAmount: 0,
            startTime: startTime,
            cliffDuration: cliffDuration,
            vestingDuration: vestingDuration,
            tgeUnlockBps: tgeUnlockBps,
            revokedVestedAmount: 0,
            revocable: revocable,
            revoked: false,
            exists: true
        });

        beneficiarySchedules[beneficiary].push(scheduleId);

        totalAllocated += totalAmount;

        emit VestingScheduleCreated(
            scheduleId,
            beneficiary,
            totalAmount
        );
    }

    function claim(
        uint256 scheduleId
    ) external nonReentrant {
        VestingSchedule storage schedule =
            schedules[scheduleId];

        if (!schedule.exists) {
            revert ScheduleDoesNotExist();
        }

        if (msg.sender != schedule.beneficiary) {
            revert NotBeneficiary();
        }

        uint256 amount = _claimableAmount(schedule);

        if (amount == 0) {
            revert NothingToClaim();
        }

        schedule.claimedAmount += amount;
        totalClaimed += amount;

        vestingToken.safeTransfer(
            schedule.beneficiary,
            amount
        );

        emit TokensClaimed(
            scheduleId,
            schedule.beneficiary,
            amount
        );
    }

    function revoke(
        uint256 scheduleId
    ) external onlyOwner nonReentrant {
        VestingSchedule storage schedule =
            schedules[scheduleId];

        if (!schedule.exists) {
            revert ScheduleDoesNotExist();
        }

        if (!schedule.revocable) {
            revert ScheduleNotRevocable();
        }

        if (schedule.revoked) {
            revert ScheduleAlreadyRevoked();
        }

        uint256 vested =
            _vestedAmount(schedule);

        uint256 unvested =
            schedule.totalAmount - vested;

        // Freeze the beneficiary's earned tokens.
        schedule.revokedVestedAmount = vested;
        schedule.revoked = true;

        // Only the unvested portion becomes available again.
        totalAllocated -= unvested;

        emit ScheduleRevoked(
            scheduleId,
            vested,
            unvested
        );
    }

    function withdrawUnallocatedTokens(
        address recipient
    ) external onlyOwner nonReentrant {
        if (recipient == address(0)) {
            revert ZeroAddress();
        }

        uint256 available =
            totalFunded - totalAllocated;

        if (available == 0) {
            revert NoUnallocatedTokens();
        }

        totalFunded -= available;

        vestingToken.safeTransfer(
            recipient,
            available
        );

        emit UnallocatedTokensWithdrawn(
            recipient,
            available
        );
    }

    function vestedAmount(
        uint256 scheduleId
    ) external view returns (uint256) {
        VestingSchedule memory schedule =
            schedules[scheduleId];

        if (!schedule.exists) {
            revert ScheduleDoesNotExist();
        }

        return _vestedAmount(schedule);
    }

    function claimableAmount(
        uint256 scheduleId
    ) external view returns (uint256) {
        VestingSchedule memory schedule =
            schedules[scheduleId];

        if (!schedule.exists) {
            revert ScheduleDoesNotExist();
        }

        return _claimableAmount(schedule);
    }

    function _vestedAmount(
        VestingSchedule memory schedule
    ) internal view returns (uint256) {
        // After revocation, vesting is frozen.
        if (schedule.revoked) {
            return schedule.revokedVestedAmount;
        }

        if (block.timestamp < schedule.startTime) {
            return 0;
        }

        uint256 tgeAmount = Math.mulDiv(
            schedule.totalAmount,
            schedule.tgeUnlockBps,
            10_000
        );

        uint256 remainingAmount =
            schedule.totalAmount - tgeAmount;

        uint256 cliffEnd =
            schedule.startTime + schedule.cliffDuration;

        if (block.timestamp < cliffEnd) {
            return tgeAmount;
        }

        uint256 vestingEnd =
            schedule.startTime + schedule.vestingDuration;

        if (block.timestamp >= vestingEnd) {
            return schedule.totalAmount;
        }

        uint256 linearDuration =
            schedule.vestingDuration - schedule.cliffDuration;

        if (linearDuration == 0) {
            return schedule.totalAmount;
        }

        uint256 elapsed =
            block.timestamp - cliffEnd;

        uint256 linearVested = Math.mulDiv(
            remainingAmount,
            elapsed,
            linearDuration
        );

        return tgeAmount + linearVested;
    }

    function _claimableAmount(
        VestingSchedule memory schedule
    ) internal view returns (uint256) {
        uint256 vested = _vestedAmount(schedule);

        if (vested <= schedule.claimedAmount) {
            return 0;
        }

        return vested - schedule.claimedAmount;
    }

    function getBeneficiarySchedules(
        address beneficiary
    ) external view returns (uint256[] memory) {
        return beneficiarySchedules[beneficiary];
    }

    function getSchedule(
        uint256 scheduleId
    ) external view returns (VestingSchedule memory) {
        VestingSchedule memory schedule =
            schedules[scheduleId];

        if (!schedule.exists) {
            revert ScheduleDoesNotExist();
        }

        return schedule;
    }

    function scheduleCountFor(
        address beneficiary
    ) external view returns (uint256) {
        return beneficiarySchedules[beneficiary].length;
    }
}
