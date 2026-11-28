
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {LaunchpadFactory} from "../src/LaunchpadFactory.sol";
import {LaunchToken} from "../src/LaunchToken.sol";
import {BondingCurve} from "../src/BondingCurve.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";

contract LaunchpadFactoryTest is Test {
    LaunchpadFactory public factory;
    MockUSDC public usdc;

    address public creator = address(0x1001);
    address public treasury = address(0x1002);
    address public liquidityReceiver = address(0x1003);
    address public liquidityManager = address(0x1004);
    address public attacker = address(0x9999);

    uint256 public constant INITIAL_TOKEN_SUPPLY =
        1_000_000 ether;

    uint256 public constant INITIAL_PAYMENT_LIQUIDITY =
        10_000 * 1e6;

    uint256 public constant GRADUATION_TARGET =
        100_000 * 1e6;

    function setUp() public {
        usdc = new MockUSDC();

        factory = new LaunchpadFactory(address(usdc));

        usdc.mint(creator, 1_000_000 * 1e6);

        vm.startPrank(creator);

        usdc.approve(
            address(factory),
            type(uint256).max
        );

        vm.stopPrank();
    }

    // ------------------------------------------------------------
    // PROJECT CONFIGURATION HELPER
    // ------------------------------------------------------------

    function _projectConfig()
        internal
        view
        returns (LaunchpadFactory.ProjectConfig memory config)
    {
        config = LaunchpadFactory.ProjectConfig({
            tokenName: "Pegasus Token",
            tokenSymbol: "PEG",
            initialTokenSupply: INITIAL_TOKEN_SUPPLY,
            initialPaymentLiquidity: INITIAL_PAYMENT_LIQUIDITY,
            graduationTarget: GRADUATION_TARGET,
            treasury: treasury,
            liquidityReceiver: liquidityReceiver,
            liquidityManager: liquidityManager,
            buyTaxBps: 200,
            sellTaxBps: 300,
            creatorShareBps: 4000,
            treasuryShareBps: 3000,
            liquidityShareBps: 2000,
            burnShareBps: 1000,
            imageURI: "ipfs://bafybeigdyrzt5sfp7udm7hu76uh7y26nf3i2q4d2w7x4k2n2j5w3v6q"
        });
    }

    // ------------------------------------------------------------
    // CREATE PROJECT HELPER
    // ------------------------------------------------------------

    function _createProject()
        internal
        returns (
            uint256 projectId,
            address tokenAddress,
            address curveAddress
        )
    {
        LaunchpadFactory.ProjectConfig memory config =
            _projectConfig();

        vm.prank(creator);

        return factory.createProject(config);
    }

    // ------------------------------------------------------------
    // TEST 1: PROJECT CREATION
    // ------------------------------------------------------------

    function testCreateProject() public {
        (
            uint256 projectId,
            address tokenAddress,
            address curveAddress
        ) = _createProject();

        assertEq(projectId, 0);

        assertTrue(tokenAddress != address(0));
        assertTrue(curveAddress != address(0));

        assertTrue(factory.projectExists(projectId));

        assertTrue(factory.isProjectToken(tokenAddress));

        assertEq(factory.projectCount(), 1);
    }

    // ------------------------------------------------------------
    // TEST 2: TOKEN CONFIGURATION
    // ------------------------------------------------------------

    function testTokenConfiguration() public {
        (
            ,
            address tokenAddress,
            address curveAddress
        ) = _createProject();

        LaunchToken token = LaunchToken(tokenAddress);

        assertEq(token.creator(), creator);

        assertEq(token.treasury(), treasury);

        assertEq(token.liquidityReceiver(), liquidityReceiver);

        assertTrue(token.isTradingVenue(curveAddress));

        assertFalse(token.factoryConfigurationEnabled());
        assertEq(token.imageURI(), "ipfs://bafybeigdyrzt5sfp7udm7hu76uh7y26nf3i2q4d2w7x4k2n2j5w3v6q");
    }

    function testProjectStoresTokenImageURI() public {
        (uint256 projectId, address tokenAddress,) = _createProject();
        string memory expectedURI = "ipfs://bafybeigdyrzt5sfp7udm7hu76uh7y26nf3i2q4d2w7x4k2n2j5w3v6q";

        LaunchpadFactory.Project memory project = factory.getProject(projectId);
        assertEq(project.imageURI, expectedURI);
        assertEq(factory.projectImageURI(projectId), expectedURI);
        assertEq(LaunchToken(tokenAddress).imageURI(), expectedURI);
    }

    function testCannotCreateProjectWithoutImageURI() public {
        LaunchpadFactory.ProjectConfig memory config = _projectConfig();
        config.imageURI = "";

        vm.expectRevert(LaunchpadFactory.InvalidImageURI.selector);
        vm.prank(creator);
        factory.createProject(config);
    }

    function testCannotCreateProjectWithMutableImageURL() public {
        LaunchpadFactory.ProjectConfig memory config = _projectConfig();
        config.imageURI = "https://example.com/token.png";

        vm.expectRevert(LaunchToken.InvalidImageURI.selector);
        vm.prank(creator);
        factory.createProject(config);
    }

    function testCreatorCannotChangeTokenImageURI() public {
        (, address tokenAddress,) = _createProject();
        LaunchToken token = LaunchToken(tokenAddress);

        vm.expectRevert(LaunchToken.NotConfigurator.selector);
        vm.prank(creator);
        token.setImageURI("ipfs://bafybeigdyrzt5sfp7udm7hu76uh7y26nf3i2q4d2w7x4k2n2j5w3v6q");
    }

    // ------------------------------------------------------------
    // TEST 3: INITIALIZE PROJECT
    // ------------------------------------------------------------

    function testInitializeProject() public {
        (
            uint256 projectId,
            address tokenAddress,
            address curveAddress
        ) = _createProject();

        LaunchToken token = LaunchToken(tokenAddress);

        BondingCurve curve = BondingCurve(curveAddress);

        vm.startPrank(creator);

        token.approve(
            address(factory),
            INITIAL_TOKEN_SUPPLY
        );

        factory.initializeProject(projectId);

        vm.stopPrank();

        LaunchpadFactory.Project memory project =
            factory.getProject(projectId);

        assertTrue(project.initialized);

        assertEq(
            token.balanceOf(curveAddress),
            INITIAL_TOKEN_SUPPLY
        );

        assertEq(
            usdc.balanceOf(curveAddress),
            INITIAL_PAYMENT_LIQUIDITY
        );

        assertEq(
            curve.saleTokenReserve(),
            INITIAL_TOKEN_SUPPLY
        );

        assertEq(
            curve.paymentTokenReserve(),
            INITIAL_PAYMENT_LIQUIDITY
        );
    }

    // ------------------------------------------------------------
    // TEST 4: UNAUTHORIZED INITIALIZATION
    // ------------------------------------------------------------

    function testCannotInitializeAnotherUsersProject()
        public
    {
        (uint256 projectId, , ) = _createProject();

        vm.expectRevert(
            LaunchpadFactory.InvalidProject.selector
        );

        vm.prank(attacker);

        factory.initializeProject(projectId);
    }

    // ------------------------------------------------------------
    // TEST 5: DOUBLE INITIALIZATION
    // ------------------------------------------------------------

    function testCannotInitializeTwice() public {
        (
            uint256 projectId,
            address tokenAddress,
        ) = _createProject();

        LaunchToken token = LaunchToken(tokenAddress);

        vm.startPrank(creator);

        token.approve(
            address(factory),
            INITIAL_TOKEN_SUPPLY
        );

        factory.initializeProject(projectId);

        vm.expectRevert(
            LaunchpadFactory.ProjectAlreadyInitialized.selector
        );

        factory.initializeProject(projectId);

        vm.stopPrank();
    }

    // ------------------------------------------------------------
    // TEST 6: INVALID GRADUATION TARGET
    // ------------------------------------------------------------

    function testCannotCreateInvalidGraduationTarget()
        public
    {
        LaunchpadFactory.ProjectConfig memory config =
            _projectConfig();

        config.graduationTarget = INITIAL_PAYMENT_LIQUIDITY;

        vm.expectRevert(
            LaunchpadFactory.InvalidGraduationTarget.selector
        );

        vm.prank(creator);

        factory.createProject(config);
    }

    // ------------------------------------------------------------
    // TEST 7: CREATOR PROJECT REGISTRATION
    // ------------------------------------------------------------

    function testCreatorProjectRegistration()
        public
    {
        _createProject();

        uint256[] memory ids =
            factory.getCreatorProjects(creator);

        assertEq(ids.length, 1);
        assertEq(ids[0], 0);
    }
}
