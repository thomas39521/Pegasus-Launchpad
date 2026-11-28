// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

interface IGraduationStatus {
    function graduated() external view returns (bool);
}

/// @notice ERC20 launch token with configurable post-graduation taxes.
/// @dev Trading venues must be registered. The DEX pair must be registered
///      by the configured LiquidityManager after the pair is created.
contract LaunchToken is ERC20 {
    uint256 public constant BPS = 10_000;
    uint256 public constant MAX_INITIAL_TAX_BPS = 500; // 5%
    uint256 public constant MAX_POST_GRADUATION_TAX_BPS = 1_000; // 10%

    address public immutable creator;
    address public immutable treasury;
    address public immutable liquidityReceiver;
    address public immutable factory;
    string public imageURI;

    address public graduationController;
    address public liquidityManager;

    // Mutable tax settings. Values are in basis points (100 = 1%).
    uint256 public buyTaxBps;
    uint256 public sellTaxBps;
    uint256 public walletTransferTaxBps;
    bool public walletTransferTaxEnabled;

    uint256 public creatorShareBps;
    uint256 public treasuryShareBps;
    uint256 public liquidityShareBps;
    uint256 public burnShareBps;

    mapping(address => bool) public isTradingVenue;
    mapping(address => mapping(address => bool)) public isTaxFreeTransfer;

    uint256 public totalBuyTaxCollected;
    uint256 public totalSellTaxCollected;
    uint256 public totalWalletTransferTaxCollected;
    uint256 public totalBurned;

    bool public factoryConfigurationEnabled;

    event TradingVenueUpdated(address indexed venue, bool enabled);
    event TaxFreeTransferUpdated(address indexed from, address indexed to, bool enabled);
    event GraduationControllerSet(address indexed controller);
    event LiquidityManagerSet(address indexed manager);
    event FactoryConfigurationDisabled();
    event PostGraduationTaxConfigUpdated(
        uint256 buyTaxBps,
        uint256 sellTaxBps,
        bool walletTransferTaxEnabled,
        uint256 walletTransferTaxBps,
        uint256 creatorShareBps,
        uint256 treasuryShareBps,
        uint256 liquidityShareBps,
        uint256 burnShareBps
    );
    event TaxCollected(
        address indexed from,
        address indexed to,
        uint8 indexed taxType, // 0 = buy, 1 = sell, 2 = wallet transfer
        uint256 taxAmount,
        uint256 creatorAmount,
        uint256 treasuryAmount,
        uint256 liquidityAmount,
        uint256 burnAmount
    );

    error ZeroAddress();
    error InvalidSupply();
    error InvalidTax();
    error InvalidDistribution();
    error NotConfigurator();
    error NotCreator();
    error NotLiquidityManager();
    error NotGraduated();
    error ControllerAlreadySet();
    error LiquidityManagerAlreadySet();
    error FactoryConfigurationAlreadyDisabled();
    error InvalidImageURI();
    error ImageURIAlreadySet();

    constructor(
        string memory name_,
        string memory symbol_,
        uint256 initialSupply_,
        address creator_,
        address treasury_,
        address liquidityReceiver_,
        address factory_,
        uint256 buyTaxBps_,
        uint256 sellTaxBps_,
        uint256 creatorShareBps_,
        uint256 treasuryShareBps_,
        uint256 liquidityShareBps_,
        uint256 burnShareBps_
    ) ERC20(name_, symbol_) {
        if (creator_ == address(0) || treasury_ == address(0) || liquidityReceiver_ == address(0) || factory_ == address(0)) {
            revert ZeroAddress();
        }
        if (initialSupply_ == 0) revert InvalidSupply();
        if (buyTaxBps_ > MAX_INITIAL_TAX_BPS || sellTaxBps_ > MAX_INITIAL_TAX_BPS) revert InvalidTax();
        _validateDistribution(creatorShareBps_, treasuryShareBps_, liquidityShareBps_, burnShareBps_);

        creator = creator_;
        treasury = treasury_;
        liquidityReceiver = liquidityReceiver_;
        factory = factory_;

        buyTaxBps = buyTaxBps_;
        sellTaxBps = sellTaxBps_;
        creatorShareBps = creatorShareBps_;
        treasuryShareBps = treasuryShareBps_;
        liquidityShareBps = liquidityShareBps_;
        burnShareBps = burnShareBps_;

        factoryConfigurationEnabled = true;
        _mint(creator_, initialSupply_);
    }

    modifier onlyConfigurator() {
        if (msg.sender != creator && !(factoryConfigurationEnabled && msg.sender == factory)) revert NotConfigurator();
        _;
    }

    modifier onlyCreator() {
        if (msg.sender != creator) revert NotCreator();
        _;
    }

    function decimals() public pure override returns (uint8) { return 18; }

    function setImageURI(string calldata imageURI_) external {
        if (msg.sender != factory || !factoryConfigurationEnabled) revert NotConfigurator();
        if (bytes(imageURI).length != 0) revert ImageURIAlreadySet();
        bytes memory uriBytes = bytes(imageURI_);
        if (uriBytes.length <= 7 || uriBytes.length > 128) revert InvalidImageURI();
        if (
            uriBytes[0] != 0x69 ||
            uriBytes[1] != 0x70 ||
            uriBytes[2] != 0x66 ||
            uriBytes[3] != 0x73 ||
            uriBytes[4] != 0x3a ||
            uriBytes[5] != 0x2f ||
            uriBytes[6] != 0x2f
        ) revert InvalidImageURI();
        imageURI = imageURI_;
    }

    function setGraduationController(address controller) external onlyConfigurator {
        if (controller == address(0)) revert ZeroAddress();
        if (graduationController != address(0)) revert ControllerAlreadySet();
        graduationController = controller;
        emit GraduationControllerSet(controller);
    }

    function setLiquidityManager(address manager) external onlyConfigurator {
        if (manager == address(0)) revert ZeroAddress();
        if (liquidityManager != address(0)) revert LiquidityManagerAlreadySet();
        liquidityManager = manager;
        emit LiquidityManagerSet(manager);
    }

    /// @notice Configure the initial bonding-curve trading venue before graduation.
    function setTradingVenue(address venue, bool enabled) external onlyConfigurator {
        if (venue == address(0)) revert ZeroAddress();
        if (_hasGraduated()) revert NotGraduated();
        isTradingVenue[venue] = enabled;
        emit TradingVenueUpdated(venue, enabled);
    }

    /// @notice Called by the LiquidityManager for a newly created DEX pair.
    function registerTradingVenue(address venue) external {
        if (msg.sender != liquidityManager) revert NotLiquidityManager();
        if (venue == address(0) || venue.code.length == 0) revert ZeroAddress();
        if (!_hasGraduated()) revert NotGraduated();
        isTradingVenue[venue] = true;
        // Adding initial liquidity from the manager into this pair must not be taxed.
        isTaxFreeTransfer[liquidityManager][venue] = true;
        emit TradingVenueUpdated(venue, true);
        emit TaxFreeTransferUpdated(liquidityManager, venue, true);
    }

    function setTaxFreeTransfer(address from, address to, bool enabled) external onlyConfigurator {
        if (from == address(0) || to == address(0)) revert ZeroAddress();
        if (_hasGraduated()) revert NotGraduated();
        isTaxFreeTransfer[from][to] = enabled;
        emit TaxFreeTransferUpdated(from, to, enabled);
    }

    /// @notice Creator may change tax rates and allocation only after curve graduation.
    function setPostGraduationTaxConfig(
        uint256 newBuyTaxBps,
        uint256 newSellTaxBps,
        bool newWalletTransferTaxEnabled,
        uint256 newWalletTransferTaxBps,
        uint256 newCreatorShareBps,
        uint256 newTreasuryShareBps,
        uint256 newLiquidityShareBps,
        uint256 newBurnShareBps
    ) external onlyCreator {
        if (!_hasGraduated()) revert NotGraduated();
        if (
            newBuyTaxBps > MAX_POST_GRADUATION_TAX_BPS ||
            newSellTaxBps > MAX_POST_GRADUATION_TAX_BPS ||
            newWalletTransferTaxBps > MAX_POST_GRADUATION_TAX_BPS
        ) revert InvalidTax();
        if (!newWalletTransferTaxEnabled && newWalletTransferTaxBps != 0) revert InvalidTax();
        _validateDistribution(newCreatorShareBps, newTreasuryShareBps, newLiquidityShareBps, newBurnShareBps);

        buyTaxBps = newBuyTaxBps;
        sellTaxBps = newSellTaxBps;
        walletTransferTaxEnabled = newWalletTransferTaxEnabled;
        walletTransferTaxBps = newWalletTransferTaxBps;
        creatorShareBps = newCreatorShareBps;
        treasuryShareBps = newTreasuryShareBps;
        liquidityShareBps = newLiquidityShareBps;
        burnShareBps = newBurnShareBps;

        emit PostGraduationTaxConfigUpdated(
            newBuyTaxBps, newSellTaxBps, newWalletTransferTaxEnabled,
            newWalletTransferTaxBps, newCreatorShareBps, newTreasuryShareBps,
            newLiquidityShareBps, newBurnShareBps
        );
    }

    function disableFactoryConfiguration() external {
        if (msg.sender != creator && msg.sender != factory) revert NotConfigurator();
        if (!factoryConfigurationEnabled) revert FactoryConfigurationAlreadyDisabled();
        factoryConfigurationEnabled = false;
        emit FactoryConfigurationDisabled();
    }

    function totalTaxCollected() external view returns (uint256) {
        return totalBuyTaxCollected + totalSellTaxCollected + totalWalletTransferTaxCollected;
    }

    function calculateBuyTax(uint256 amount) external view returns (uint256) {
        return Math.mulDiv(amount, buyTaxBps, BPS);
    }

    function calculateSellTax(uint256 amount) external view returns (uint256) {
        return Math.mulDiv(amount, sellTaxBps, BPS);
    }

    function _update(address from, address to, uint256 value) internal override {
        if (from == address(0) || to == address(0)) {
            super._update(from, to, value);
            return;
        }
        if (isTaxFreeTransfer[from][to]) {
            super._update(from, to, value);
            return;
        }

        bool fromVenue = isTradingVenue[from];
        bool toVenue = isTradingVenue[to];

        if (fromVenue && !toVenue) {
            _transferWithTax(from, to, value, buyTaxBps, 0);
        } else if (!fromVenue && toVenue) {
            _transferWithTax(from, to, value, sellTaxBps, 1);
        } else if (!fromVenue && !toVenue && walletTransferTaxEnabled) {
            _transferWithTax(from, to, value, walletTransferTaxBps, 2);
        } else {
            super._update(from, to, value);
        }
    }

    function _transferWithTax(address from, address to, uint256 amount, uint256 taxBps, uint8 taxType) internal {
        uint256 taxAmount = Math.mulDiv(amount, taxBps, BPS);
        if (taxAmount == 0) {
            super._update(from, to, amount);
            return;
        }
        uint256 creatorAmount = Math.mulDiv(taxAmount, creatorShareBps, BPS);
        uint256 treasuryAmount = Math.mulDiv(taxAmount, treasuryShareBps, BPS);
        uint256 liquidityAmount = Math.mulDiv(taxAmount, liquidityShareBps, BPS);
        uint256 burnAmount = taxAmount - creatorAmount - treasuryAmount - liquidityAmount;

        super._update(from, to, amount - taxAmount);
        if (creatorAmount > 0) super._update(from, creator, creatorAmount);
        if (treasuryAmount > 0) super._update(from, treasury, treasuryAmount);
        if (liquidityAmount > 0) super._update(from, liquidityReceiver, liquidityAmount);
        if (burnAmount > 0) {
            super._update(from, address(0), burnAmount);
            totalBurned += burnAmount;
        }

        if (taxType == 0) totalBuyTaxCollected += taxAmount;
        else if (taxType == 1) totalSellTaxCollected += taxAmount;
        else totalWalletTransferTaxCollected += taxAmount;

        emit TaxCollected(from, to, taxType, taxAmount, creatorAmount, treasuryAmount, liquidityAmount, burnAmount);
    }

    function _hasGraduated() internal view returns (bool) {
        if (graduationController == address(0)) return false;
        return IGraduationStatus(graduationController).graduated();
    }

    function _validateDistribution(uint256 creatorShare, uint256 treasuryShare, uint256 liquidityShare, uint256 burnShare) internal pure {
        if (creatorShare > BPS || treasuryShare > BPS || liquidityShare > BPS || burnShare > BPS) revert InvalidDistribution();
        if (creatorShare + treasuryShare + liquidityShare + burnShare != BPS) revert InvalidDistribution();
    }
}
