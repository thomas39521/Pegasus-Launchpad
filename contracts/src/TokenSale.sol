// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {
    IERC20
} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {
    SafeERC20
} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {
    ReentrancyGuard
} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";


interface IAllocationManager {

    function recordRequest(
        address user,
        uint256 newAmount
    )
        external;

    function finalizeFromSale()
        external;

    function allocation(
        address user
    )
        external
        view
        returns (uint256);

    function getParticipantCount()
        external
        view
        returns (uint256);

    function getParticipant(
        uint256 index
    )
        external
        view
        returns (address);
}


contract TokenSale is ReentrancyGuard {

    using SafeERC20 for IERC20;


    // ------------------------------------------------------------
    // Tokens
    // ------------------------------------------------------------

    IERC20 public immutable paymentToken;

    IERC20 public immutable saleToken;


    // ------------------------------------------------------------
    // Addresses
    // ------------------------------------------------------------

    address public immutable owner;

    IAllocationManager public immutable allocationManager;


    // ------------------------------------------------------------
    // Sale configuration
    // ------------------------------------------------------------

    uint256 public immutable saleStart;

    uint256 public immutable saleEnd;

    /*
        Price of 1 whole sale token in payment-token
        base units.

        Example:

        1 EXM = 0.10 USDC

        USDC has 6 decimals.

        Therefore:

        pricePerToken = 100,000

        because:

        0.10 USDC
        =
        100,000 USDC base units
    */
    uint256 public immutable pricePerToken;


    /*
        Maximum number of sale tokens that can
        ultimately be allocated.

        IMPORTANT:

        This is NOT the maximum amount users
        can request.

        Users may collectively request more
        than this amount.

        Example:

        tokenCap = 20M

        totalRequested = 30M

        AllocationManager distributes only
        20M tokens pro-rata.
    */
    uint256 public immutable tokenCap;


    // ------------------------------------------------------------
    // Sale accounting
    // ------------------------------------------------------------

    /*
        Total amount requested by participants.

        This replaces the old meaning of
        totalTokensSold.
    */
    uint256 public totalTokensRequested;


    /*
        Total amount of payment tokens collected
        from participants.

        This can temporarily be greater than the
        final sale value because oversubscribed
        users receive refunds.
    */
    uint256 public totalPaymentReceived;


    /*
        Total tokens finally allocated after
        AllocationManager finalization.
    */
    uint256 public totalTokensAllocated;


    /*
        Total sale tokens already claimed.
    */
    uint256 public totalTokensClaimed;


    /*
        Total payment tokens that users are entitled
        to receive back.
    */
    uint256 public totalRefundDue;


    /*
        Total payment tokens already refunded.
    */
    uint256 public totalRefunded;


    bool public finalized;


    // ------------------------------------------------------------
    // User accounting
    // ------------------------------------------------------------

    /*
        Amount of sale tokens requested by each user.

        This is NOT necessarily the final amount
        they receive.
    */
    mapping(address => uint256)
        public purchased;


    /*
        Payment amount deposited by each user.
    */
    mapping(address => uint256)
        public contributed;


    /*
        Prevents a user from claiming twice.
    */
    mapping(address => bool)
        public claimed;


    // ------------------------------------------------------------
    // Events
    // ------------------------------------------------------------

    event Purchased(
        address indexed buyer,
        uint256 tokenAmount,
        uint256 paymentAmount
    );


    event Finalized();


    event Claimed(
        address indexed buyer,
        uint256 allocatedAmount,
        uint256 refundAmount
    );


    event UnsoldTokensWithdrawn(
        address indexed recipient,
        uint256 amount
    );


    event PaymentWithdrawn(
        address indexed recipient,
        uint256 amount
    );


    // ------------------------------------------------------------
    // Errors
    // ------------------------------------------------------------

    error NotOwner();

    error SaleNotStarted();

    error SaleEnded();

    error SaleNotEnded();

    error SaleAlreadyFinalized();

    error InvalidAmount();

    error InsufficientSaleTokens();

    error InvalidSalePeriod();

    error InvalidPrice();

    error InvalidTokenCap();

    error InvalidAddress();

    error AllocationManagerNotFinalized();

    error AlreadyClaimed();

    error NothingToClaim();

    error InsufficientPaymentBalance();


    // ------------------------------------------------------------
    // Constructor
    // ------------------------------------------------------------

    constructor(
        address paymentToken_,
        address saleToken_,
        address allocationManager_,
        uint256 saleStart_,
        uint256 saleEnd_,
        uint256 pricePerToken_,
        uint256 tokenCap_
    ) {

        if (paymentToken_ == address(0)) {
            revert InvalidAddress();
        }

        if (saleToken_ == address(0)) {
            revert InvalidAddress();
        }

        if (allocationManager_ == address(0)) {
            revert InvalidAddress();
        }

        if (saleStart_ >= saleEnd_) {
            revert InvalidSalePeriod();
        }

        if (pricePerToken_ == 0) {
            revert InvalidPrice();
        }

        if (tokenCap_ == 0) {
            revert InvalidTokenCap();
        }


        paymentToken =
            IERC20(paymentToken_);

        saleToken =
            IERC20(saleToken_);

        allocationManager =
            IAllocationManager(
                allocationManager_
            );


        owner =
            msg.sender;


        saleStart =
            saleStart_;

        saleEnd =
            saleEnd_;

        pricePerToken =
            pricePerToken_;

        tokenCap =
            tokenCap_;
    }


    // ------------------------------------------------------------
    // Modifiers
    // ------------------------------------------------------------

    modifier onlyOwner() {

        if (msg.sender != owner) {
            revert NotOwner();
        }

        _;
    }


    // ------------------------------------------------------------
    // Buy
    // ------------------------------------------------------------

    function buy(
        uint256 tokenAmount
    )
        external
        nonReentrant
    {

        if (block.timestamp < saleStart) {
            revert SaleNotStarted();
        }

        if (block.timestamp > saleEnd) {
            revert SaleEnded();
        }

        if (finalized) {
            revert SaleAlreadyFinalized();
        }

        if (tokenAmount == 0) {
            revert InvalidAmount();
        }


        /*
            IMPORTANT:

            We intentionally DO NOT check:

                totalRequested + tokenAmount
                    <= tokenCap

            because oversubscription is allowed.

            Example:

                tokenCap       = 20M
                totalRequested = 30M

            AllocationManager will later reduce
            each user's final allocation.
        */


        uint256 paymentAmount =
            calculatePayment(
                tokenAmount
            );


        if (paymentAmount == 0) {
            revert InvalidAmount();
        }


        /*
            Checks
            ↓
            Effects
            ↓
            Interactions
        */

        uint256 newRequestedAmount =
            purchased[msg.sender]
            + tokenAmount;


        uint256 newTotalRequested =
            totalTokensRequested
            + tokenAmount;


        /*
            Update internal accounting before
            interacting with the payment token.
        */

        purchased[msg.sender] =
            newRequestedAmount;

        contributed[msg.sender] +=
            paymentAmount;

        totalTokensRequested =
            newTotalRequested;

        totalPaymentReceived +=
            paymentAmount;


        /*
            Tell AllocationManager the user's
            new total request.

            Example:

            First buy:

                Alice = 5M

            Second buy:

                Alice = 8M

            AllocationManager receives:

                8M

            rather than creating another
            participant.
        */

        allocationManager.recordRequest(
            msg.sender,
            newRequestedAmount
        );


        /*
            Collect payment.

            User must have previously approved:

                TokenSale
                    ↓
                USDC allowance
        */

        paymentToken.safeTransferFrom(
            msg.sender,
            address(this),
            paymentAmount
        );


        emit Purchased(
            msg.sender,
            tokenAmount,
            paymentAmount
        );
    }


    // ------------------------------------------------------------
    // Finalize
    // ------------------------------------------------------------

    function finalize()
        external
        onlyOwner
        nonReentrant
    {

        if (block.timestamp <= saleEnd) {
            revert SaleNotEnded();
        }

        if (finalized) {
            revert SaleAlreadyFinalized();
        }


        /*
            Ask AllocationManager to calculate
            final allocations.
        */

        allocationManager.finalizeFromSale();


        uint256 participantCount =
            allocationManager
                .getParticipantCount();


        uint256 allocatedTotal;


        /*
            Calculate:

                1. total allocated tokens
                2. total refunds owed
        */

        for (
            uint256 i = 0;
            i < participantCount;
            i++
        ) {

            address user =
                allocationManager
                    .getParticipant(i);


            uint256 requestedAmount =
                purchased[user];


            uint256 allocatedAmount =
                allocationManager
                    .allocation(user);


            allocatedTotal +=
                allocatedAmount;


            uint256 allocationPayment =
                calculatePayment(
                    allocatedAmount
                );


            uint256 userContribution =
                contributed[user];


            /*
                The difference is the user's
                refund.

                Example:

                    Requested = 5M
                    Allocated = 3.333M

                    User paid for 5M.

                    Refund =
                        payment(5M)
                        -
                        payment(3.333M)
                */

            if (
                userContribution >
                allocationPayment
            ) {

                totalRefundDue +=
                    userContribution
                    - allocationPayment;
            }
        }


        totalTokensAllocated =
            allocatedTotal;


        finalized = true;


        emit Finalized();
    }


    // ------------------------------------------------------------
    // Claim
    // ------------------------------------------------------------

    function claim()
        external
        nonReentrant
    {

        if (!finalized) {
            revert AllocationManagerNotFinalized();
        }

        if (claimed[msg.sender]) {
            revert AlreadyClaimed();
        }


        uint256 requestedAmount =
            purchased[msg.sender];


        if (requestedAmount == 0) {
            revert NothingToClaim();
        }


        uint256 allocatedAmount =
            allocationManager
                .allocation(msg.sender);


        uint256 paymentForAllocation =
            calculatePayment(
                allocatedAmount
            );


        uint256 userContribution =
            contributed[msg.sender];


        uint256 refundAmount;


        if (
            userContribution >
            paymentForAllocation
        ) {

            refundAmount =
                userContribution
                - paymentForAllocation;
        }


        /*
            Effects before external interactions.
        */

        claimed[msg.sender] =
            true;

        totalTokensClaimed +=
            allocatedAmount;

        totalRefunded +=
            refundAmount;


        /*
            Send sale tokens.
        */

        if (allocatedAmount > 0) {

            saleToken.safeTransfer(
                msg.sender,
                allocatedAmount
            );
        }


        /*
            Return excess payment.
        */

        if (refundAmount > 0) {

            paymentToken.safeTransfer(
                msg.sender,
                refundAmount
            );
        }


        emit Claimed(
            msg.sender,
            allocatedAmount,
            refundAmount
        );
    }


    // ------------------------------------------------------------
    // Withdraw payment
    // ------------------------------------------------------------

    function withdrawPayment()
        external
        onlyOwner
        nonReentrant
    {

        if (!finalized) {
            revert SaleAlreadyFinalized();
        }


        /*
            Keep enough USDC inside the contract
            to satisfy refunds that have not yet
            been claimed.
        */

        uint256 remainingRefunds =
            totalRefundDue
            - totalRefunded;


        uint256 balance =
            paymentToken.balanceOf(
                address(this)
            );


        if (
            balance <= remainingRefunds
        ) {
            revert InsufficientPaymentBalance();
        }


        uint256 amount =
            balance
            - remainingRefunds;


        paymentToken.safeTransfer(
            owner,
            amount
        );


        emit PaymentWithdrawn(
            owner,
            amount
        );
    }


    // ------------------------------------------------------------
    // Withdraw unsold tokens
    // ------------------------------------------------------------

    function withdrawUnsoldTokens()
        external
        onlyOwner
        nonReentrant
    {

        if (!finalized) {
            revert SaleAlreadyFinalized();
        }


        /*
            Some allocated tokens may still be
            waiting for users to claim.

            We must NOT withdraw those tokens.
        */

        uint256 unclaimedAllocated =
            totalTokensAllocated
            - totalTokensClaimed;


        uint256 balance =
            saleToken.balanceOf(
                address(this)
            );


        if (
            balance <= unclaimedAllocated
        ) {
            return;
        }


        uint256 amount =
            balance
            - unclaimedAllocated;


        saleToken.safeTransfer(
            owner,
            amount
        );


        emit UnsoldTokensWithdrawn(
            owner,
            amount
        );
    }


    // ------------------------------------------------------------
    // Calculate payment
    // ------------------------------------------------------------

    function calculatePayment(
        uint256 tokenAmount
    )
        public
        view
        returns (uint256)
    {
        return
            tokenAmount
            * pricePerToken
            / 1e18;
    }


    // ------------------------------------------------------------
    // Remaining allocation
    // ------------------------------------------------------------

    function remainingTokens()
        external
        view
        returns (uint256)
    {

        if (
            totalTokensAllocated
            >= tokenCap
        ) {
            return 0;
        }

        return
            tokenCap
            - totalTokensAllocated;
    }


    // ------------------------------------------------------------
    // Sale token balance
    // ------------------------------------------------------------

    function saleTokenBalance()
        external
        view
        returns (uint256)
    {
        return
            saleToken.balanceOf(
                address(this)
            );
    }


    // ------------------------------------------------------------
    // Payment token balance
    // ------------------------------------------------------------

    function paymentTokenBalance()
        external
        view
        returns (uint256)
    {
        return
            paymentToken.balanceOf(
                address(this)
            );
    }
}