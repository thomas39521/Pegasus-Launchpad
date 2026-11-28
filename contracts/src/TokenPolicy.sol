// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

contract TokenPolicy {
    address public immutable creator;
    bool public graduated;
    uint16 public buyTaxBps;
    uint16 public sellTaxBps;
    uint16 public constant MAX_TAX_BPS=1000;
    error NotCreator(); error Graduated(); error InvalidTax();
    constructor(address creator_,uint16 buyTax_,uint16 sellTax_){creator=creator_; _setTaxes(buyTax_,sellTax_);}
    modifier onlyCreator(){if(msg.sender!=creator)revert NotCreator();_;}
    function setTaxes(uint16 buyTax_,uint16 sellTax_) external onlyCreator {if(graduated)revert Graduated();_setTaxes(buyTax_,sellTax_);}
    function _setTaxes(uint16 a,uint16 b) internal {if(a>MAX_TAX_BPS||b>MAX_TAX_BPS)revert InvalidTax();buyTaxBps=a;sellTaxBps=b;}
    function graduate() external onlyCreator {graduated=true;}
}
