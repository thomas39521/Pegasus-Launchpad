// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

contract LaunchpadFactory {
    struct ProjectConfig { address creator; string name; string symbol; uint256 initialSupply; uint256 graduationTarget; uint16 buyTaxBps; uint16 sellTaxBps; }
    struct Project { uint256 id; address creator; address token; address bondingCurve; uint256 graduationTarget; uint16 buyTaxBps; uint16 sellTaxBps; bool exists; bool graduated; }
    uint256 public projectCount; address public immutable paymentToken;
    mapping(uint256=>Project) public projects;
    event ProjectCreated(uint256 indexed projectId,address indexed creator,address token,address curve);
    event Graduated(uint256 indexed projectId);
    constructor(address paymentToken_){paymentToken=paymentToken_;}
    function createProject(ProjectConfig calldata c) external returns(uint256 id,address token,address curve){
        require(c.creator==msg.sender,"creator"); require(c.initialSupply>0,"supply"); require(c.buyTaxBps<=1000 && c.sellTaxBps<=1000,"tax");
        id=++projectCount; projects[id]=Project(id,c.creator,address(0),address(0),c.graduationTarget,c.buyTaxBps,c.sellTaxBps,true,false); emit ProjectCreated(id,c.creator,address(0),address(0));
    }
    function markGraduated(uint256 id) external { Project storage p=projects[id]; require(p.exists,"project"); p.graduated=true; emit Graduated(id); }
}
