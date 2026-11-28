// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {Test} from "forge-std/Test.sol";
import {TokenPolicy} from "../src/TokenPolicy.sol";
contract TokenPolicyTest is Test { function testLocksAfterGraduation() external { TokenPolicy p=new TokenPolicy(address(this),200,300); p.graduate(); vm.expectRevert(TokenPolicy.Graduated.selector); p.setTaxes(300,400); } }
