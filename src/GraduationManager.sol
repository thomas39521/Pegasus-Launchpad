// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

interface IBondingCurve {
    function graduated() external view returns (bool);

    function saleToken() external view returns (IERC20);

    function paymentToken() external view returns (IERC20);

    function saleTokenReserve()
        external
        view
        returns (uint256);

    function paymentTokenReserve()
        external
        view
        returns (uint256);

    function graduate() external;
}


contract GraduationManager is ReentrancyGuard {

    using SafeERC20 for IERC20;


    // ============================================================
    // PROJECT
    // ============================================================

    IBondingCurve public immutable bondingCurve;

    IERC20 public immutable saleToken;

    IERC20 public immutable paymentToken;


    // ============================================================
    // ADMIN
    // ============================================================

    address public immutable owner;


    // ============================================================
    // GRADUATION STATE
    // ============================================================

    bool public finalized;

    uint256 public finalSaleTokenReserve;

    uint256 public finalPaymentTokenReserve;


    // ============================================================
    // EVENTS
    // ============================================================

    event GraduationFinalized(
        uint256 saleTokenReserve,
        uint256 paymentTokenReserve
    );


    // ============================================================
    // ERRORS
    // ============================================================

    error NotOwner();

    error ZeroAddress();

    error AlreadyFinalized();

    error CurveNotGraduated();


    // ============================================================
    // CONSTRUCTOR
    // ============================================================

    constructor(
        address bondingCurve_
    ) {
        if (
            bondingCurve_
            == address(0)
        ) {
            revert ZeroAddress();
        }

        bondingCurve =
            IBondingCurve(
                bondingCurve_
            );

        saleToken =
            bondingCurve.saleToken();

        paymentToken =
            bondingCurve.paymentToken();

        owner =
            msg.sender;
    }


    // ============================================================
    // MODIFIER
    // ============================================================

    modifier onlyOwner() {
        if (
            msg.sender
            != owner
        ) {
            revert NotOwner();
        }

        _;
    }


    // ============================================================
    // FINALIZE GRADUATION
    // ============================================================

    function finalizeGraduation()
        external
        onlyOwner
        nonReentrant
    {
        if (finalized) {
            revert AlreadyFinalized();
        }

        if (
            !bondingCurve.graduated()
        ) {
            revert CurveNotGraduated();
        }


        /*
            Read the final curve reserves.

            These values represent the state of the
            bonding curve at the moment graduation
            is finalized.
        */

        finalSaleTokenReserve =
            bondingCurve.saleTokenReserve();

        finalPaymentTokenReserve =
            bondingCurve.paymentTokenReserve();


        finalized = true;


        emit GraduationFinalized(
            finalSaleTokenReserve,
            finalPaymentTokenReserve
        );
    }


    // ============================================================
    // FORCE CURVE GRADUATION
    // ============================================================

    /*
        This function allows the manager to ask the
        bonding curve to graduate.

        The curve itself decides whether its
        graduation condition has actually been reached.
    */

    function triggerGraduation()
        external
        onlyOwner
        nonReentrant
    {
        bondingCurve.graduate();
    }


    // ============================================================
    // VIEW FUNCTIONS
    // ============================================================

    function isReadyForLiquidity()
        external
        view
        returns (bool)
    {
        return finalized;
    }


    function liquidityTokenAmount()
        external
        view
        returns (uint256)
    {
        if (!finalized) {
            return 0;
        }

        return finalSaleTokenReserve;
    }


    function liquidityPaymentAmount()
        external
        view
        returns (uint256)
    {
        if (!finalized) {
            return 0;
        }

        return finalPaymentTokenReserve;
    }
}