
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

import {LaunchToken} from "./LaunchToken.sol";
import {BondingCurve} from "./BondingCurve.sol";

contract LaunchpadFactory is ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 public constant BPS = 10_000;
    uint256 public constant MAX_TOKEN_TAX_BPS = 500;
    uint256 public constant DEFAULT_CURVE_FEE_BPS = 100;

    IERC20 public immutable paymentToken;

    uint256 public projectCount;

    // ------------------------------------------------------------
    // STRUCTS
    // ------------------------------------------------------------

    struct ProjectConfig {
        string tokenName;
        string tokenSymbol;

        uint256 initialTokenSupply;
        uint256 initialPaymentLiquidity;
        uint256 graduationTarget;

        address treasury;
        address liquidityReceiver;
        address liquidityManager;

        uint256 buyTaxBps;
        uint256 sellTaxBps;

        uint256 creatorShareBps;
        uint256 treasuryShareBps;
        uint256 liquidityShareBps;
        uint256 burnShareBps;

        string imageURI;
    }

    struct Project {
        uint256 id;

        address creator;
        address token;
        address bondingCurve;
        address treasury;
        address liquidityReceiver;
        address liquidityManager;

        uint256 initialTokenSupply;
        uint256 initialPaymentLiquidity;
        uint256 graduationTarget;

        uint256 curveFeeBps;

        uint256 buyTaxBps;
        uint256 sellTaxBps;

        uint256 creatorShareBps;
        uint256 treasuryShareBps;
        uint256 liquidityShareBps;
        uint256 burnShareBps;

        bool exists;
        bool initialized;

        string imageURI;
    }

    // ------------------------------------------------------------
    // STORAGE
    // ------------------------------------------------------------

    mapping(uint256 => Project) private projects;

    mapping(address => uint256[]) private creatorProjects;

    mapping(address => bool) public isProjectToken;

    // ------------------------------------------------------------
    // EVENTS
    // ------------------------------------------------------------

    event ProjectCreated(
        uint256 indexed projectId,
        address indexed creator,
        address indexed token,
        address bondingCurve,
        address treasury,
        address liquidityReceiver,
        address liquidityManager,
        uint256 initialTokenSupply,
        uint256 initialPaymentLiquidity,
        uint256 graduationTarget,
        string imageURI
    );

    event ProjectInitialized(
        uint256 indexed projectId,
        address indexed creator,
        address indexed bondingCurve,
        uint256 tokenAmount,
        uint256 paymentAmount
    );

    // ------------------------------------------------------------
    // ERRORS
    // ------------------------------------------------------------

    error ZeroAddress();
    error InvalidToken();
    error InvalidSupply();
    error InvalidLiquidity();
    error InvalidGraduationTarget();
    error InvalidTax();
    error InvalidDistribution();
    error InvalidImageURI();
    error ProjectDoesNotExist();
    error InvalidProject();
    error ProjectAlreadyInitialized();
    error BalanceMismatch();

    // ------------------------------------------------------------
    // CONSTRUCTOR
    // ------------------------------------------------------------

    constructor(address paymentToken_) {
        if (paymentToken_ == address(0)) {
            revert ZeroAddress();
        }

        if (paymentToken_.code.length == 0) {
            revert InvalidToken();
        }

        paymentToken = IERC20(paymentToken_);
    }

    // ------------------------------------------------------------
    // CREATE PROJECT
    // ------------------------------------------------------------

    function createProject(
        ProjectConfig calldata config
    )
        external
        nonReentrant
        returns (
            uint256 projectId,
            address tokenAddress,
            address curveAddress
        )
    {
        address creator = msg.sender;

        // 1. Validate the configuration.
        _validateConfig(config);

        // 2. Deploy the project token.
        LaunchToken token = _deployToken(config, creator);
        tokenAddress = address(token);

        // 3. Deploy the bonding curve.
        BondingCurve curve = _deployCurve(
            tokenAddress,
            config.graduationTarget
        );

        curveAddress = address(curve);

        // 4. Configure the token and curve.
        _configureToken(
            token,
            curveAddress,
            config,
            creator
        );

        // 5. Register the project.
        projectId = projectCount;

        _storeProject(
            projectId,
            creator,
            tokenAddress,
            curveAddress,
            config
        );

        creatorProjects[creator].push(projectId);

        isProjectToken[tokenAddress] = true;

        projectCount++;

        // 6. Emit the creation event.
        _emitProjectCreated(
            projectId,
            creator,
            tokenAddress,
            curveAddress,
            config
        );
    }

    // ------------------------------------------------------------
    // CONFIGURATION VALIDATION
    // ------------------------------------------------------------

    function _validateConfig(
        ProjectConfig calldata config
    ) private pure {
        if (
            config.treasury == address(0) ||
            config.liquidityReceiver == address(0) ||
            config.liquidityManager == address(0)
        ) {
            revert ZeroAddress();
        }

        if (config.initialTokenSupply == 0) {
            revert InvalidSupply();
        }

        uint256 imageURILength = bytes(config.imageURI).length;
        if (imageURILength <= 7 || imageURILength > 128) {
            revert InvalidImageURI();
        }

        if (config.initialPaymentLiquidity == 0) {
            revert InvalidLiquidity();
        }

        if (
            config.graduationTarget == 0 ||
            config.graduationTarget <= config.initialPaymentLiquidity
        ) {
            revert InvalidGraduationTarget();
        }

        if (
            config.buyTaxBps > MAX_TOKEN_TAX_BPS ||
            config.sellTaxBps > MAX_TOKEN_TAX_BPS
        ) {
            revert InvalidTax();
        }

        if (
            config.creatorShareBps > BPS ||
            config.treasuryShareBps > BPS ||
            config.liquidityShareBps > BPS ||
            config.burnShareBps > BPS
        ) {
            revert InvalidDistribution();
        }

        uint256 totalDistribution =
            config.creatorShareBps +
            config.treasuryShareBps +
            config.liquidityShareBps +
            config.burnShareBps;

        if (totalDistribution != BPS) {
            revert InvalidDistribution();
        }
    }

    // ------------------------------------------------------------
    // TOKEN DEPLOYMENT
    // ------------------------------------------------------------

    function _deployToken(
        ProjectConfig calldata config,
        address creator
    ) private returns (LaunchToken) {
        return new LaunchToken(
            config.tokenName,
            config.tokenSymbol,
            config.initialTokenSupply,
            creator,
            config.treasury,
            config.liquidityReceiver,
            address(this),
            config.buyTaxBps,
            config.sellTaxBps,
            config.creatorShareBps,
            config.treasuryShareBps,
            config.liquidityShareBps,
            config.burnShareBps
        );
    }

    // ------------------------------------------------------------
    // BONDING CURVE DEPLOYMENT
    // ------------------------------------------------------------

    function _deployCurve(
        address tokenAddress,
        uint256 graduationTarget
    ) private returns (BondingCurve) {
        return new BondingCurve(
            tokenAddress,
            address(paymentToken),
            DEFAULT_CURVE_FEE_BPS,
            graduationTarget
        );
    }

    // ------------------------------------------------------------
    // TOKEN CONFIGURATION
    // ------------------------------------------------------------

    function _configureToken(
        LaunchToken token,
        address curveAddress,
        ProjectConfig calldata config,
        address creator
    ) private {
        // Configure liquidity manager and graduation controller.
        BondingCurve curve = BondingCurve(curveAddress);

        curve.setLiquidityManager(config.liquidityManager);
        token.setGraduationController(curveAddress);
        token.setLiquidityManager(config.liquidityManager);

        // Register bonding curve as a trading venue.
        token.setTradingVenue(curveAddress, true);

        // Make initial funding transfers tax-free.
        token.setTaxFreeTransfer(
            creator,
            address(this),
            true
        );

        token.setTaxFreeTransfer(
            address(this),
            curveAddress,
            true
        );

        // Make reserve migration tax-free.
        token.setTaxFreeTransfer(
            curveAddress,
            config.liquidityManager,
            true
        );

        token.setImageURI(config.imageURI);

        // Disable factory configuration privileges.
        token.disableFactoryConfiguration();
    }

    // ------------------------------------------------------------
    // PROJECT REGISTRATION
    // ------------------------------------------------------------

    function _storeProject(
        uint256 projectId,
        address creator,
        address tokenAddress,
        address curveAddress,
        ProjectConfig calldata config
    ) private {
        Project storage project = projects[projectId];

        project.id = projectId;

        project.creator = creator;
        project.token = tokenAddress;
        project.bondingCurve = curveAddress;

        project.treasury = config.treasury;
        project.liquidityReceiver = config.liquidityReceiver;
        project.liquidityManager = config.liquidityManager;

        project.initialTokenSupply = config.initialTokenSupply;
        project.initialPaymentLiquidity = config.initialPaymentLiquidity;
        project.graduationTarget = config.graduationTarget;

        project.curveFeeBps = DEFAULT_CURVE_FEE_BPS;

        project.buyTaxBps = config.buyTaxBps;
        project.sellTaxBps = config.sellTaxBps;

        project.creatorShareBps = config.creatorShareBps;
        project.treasuryShareBps = config.treasuryShareBps;
        project.liquidityShareBps = config.liquidityShareBps;
        project.burnShareBps = config.burnShareBps;

        project.exists = true;
        project.initialized = false;
        project.imageURI = config.imageURI;
    }

    // ------------------------------------------------------------
    // PROJECT CREATION EVENT
    // ------------------------------------------------------------

    function _emitProjectCreated(
        uint256 projectId,
        address creator,
        address tokenAddress,
        address curveAddress,
        ProjectConfig calldata config
    ) private {
        emit ProjectCreated(
            projectId,
            creator,
            tokenAddress,
            curveAddress,
            config.treasury,
            config.liquidityReceiver,
            config.liquidityManager,
            config.initialTokenSupply,
            config.initialPaymentLiquidity,
            config.graduationTarget,
            config.imageURI
        );
    }

    // ------------------------------------------------------------
    // INITIALIZE PROJECT
    // ------------------------------------------------------------

    function initializeProject(
        uint256 projectId
    ) external nonReentrant {
        Project storage project = projects[projectId];

        if (!project.exists) {
            revert ProjectDoesNotExist();
        }

        if (msg.sender != project.creator) {
            revert InvalidProject();
        }

        if (project.initialized) {
            revert ProjectAlreadyInitialized();
        }

        // Effects before external interactions.
        project.initialized = true;

        IERC20 token = IERC20(project.token);

        BondingCurve curve = BondingCurve(
            project.bondingCurve
        );

        // 1. Transfer initial token supply from creator.
        _transferFromExact(
            token,
            msg.sender,
            address(this),
            project.initialTokenSupply
        );

        // 2. Transfer initial payment liquidity from creator.
        _transferFromExact(
            paymentToken,
            msg.sender,
            address(this),
            project.initialPaymentLiquidity
        );

        // 3. Approve the bonding curve.
        token.forceApprove(
            address(curve),
            project.initialTokenSupply
        );

        paymentToken.forceApprove(
            address(curve),
            project.initialPaymentLiquidity
        );

        // 4. The curve pulls both assets from the factory.
        curve.initialize(
            project.initialTokenSupply,
            project.initialPaymentLiquidity
        );

        // 5. Reset approvals.
        token.forceApprove(address(curve), 0);

        paymentToken.forceApprove(address(curve), 0);

        emit ProjectInitialized(
            projectId,
            msg.sender,
            address(curve),
            project.initialTokenSupply,
            project.initialPaymentLiquidity
        );
    }

    // ------------------------------------------------------------
    // EXACT TRANSFER HELPER
    // ------------------------------------------------------------

    function _transferFromExact(
        IERC20 token,
        address from,
        address to,
        uint256 amount
    ) internal {
        uint256 balanceBefore = token.balanceOf(to);

        token.safeTransferFrom(
            from,
            to,
            amount
        );

        uint256 balanceAfter = token.balanceOf(to);

        if (
            balanceAfter < balanceBefore ||
            balanceAfter - balanceBefore != amount
        ) {
            revert BalanceMismatch();
        }
    }

    // ------------------------------------------------------------
    // PROJECT INFORMATION
    // ------------------------------------------------------------

    function getProject(
        uint256 projectId
    ) external view returns (Project memory) {
        Project memory project = projects[projectId];

        if (!project.exists) {
            revert ProjectDoesNotExist();
        }

        return project;
    }

    function getCreatorProjects(
        address creator
    ) external view returns (uint256[] memory) {
        return creatorProjects[creator];
    }

    function projectExists(
        uint256 projectId
    ) external view returns (bool) {
        return projects[projectId].exists;
    }

    function projectToken(
        uint256 projectId
    ) external view returns (address) {
        Project memory project = projects[projectId];

        if (!project.exists) {
            revert ProjectDoesNotExist();
        }

        return project.token;
    }

    function projectCurve(
        uint256 projectId
    ) external view returns (address) {
        Project memory project = projects[projectId];

        if (!project.exists) {
            revert ProjectDoesNotExist();
        }

        return project.bondingCurve;
    }

    function projectImageURI(
        uint256 projectId
    ) external view returns (string memory) {
        Project memory project = projects[projectId];

        if (!project.exists) {
            revert ProjectDoesNotExist();
        }

        return project.imageURI;
    }
}
