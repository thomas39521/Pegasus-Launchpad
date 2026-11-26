// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

contract LaunchToken is ERC20 {
    uint256 public constant BPS = 10_000;
    uint256 public constant MAX_TAX_BPS = 500;

    address public immutable creator;
    address public immutable treasury;
    address public immutable liquidityReceiver;
    address public immutable factory;

    uint256 public immutable buyTaxBps;
    uint256 public immutable sellTaxBps;

    uint256 public immutable creatorShareBps;
    uint256 public immutable treasuryShareBps;
    uint256 public immutable liquidityShareBps;
    uint256 public immutable burnShareBps;

    mapping(address => bool) public isTradingVenue;

    mapping(address => mapping(address => bool))
        public isTaxFreeTransfer;

    uint256 public totalBuyTaxCollected;
    uint256 public totalSellTaxCollected;
    uint256 public totalBurned;

    bool public factoryConfigurationEnabled;

    event TradingVenueUpdated(
        address indexed venue,
        bool enabled
    );

    event TaxFreeTransferUpdated(
        address indexed from,
        address indexed to,
        bool enabled
    );

    event FactoryConfigurationDisabled();

    event TaxCollected(
        address indexed from,
        address indexed to,
        bool indexed isBuy,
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
    error FactoryConfigurationAlreadyDisabled();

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
        if (
            creator_ == address(0) ||
            treasury_ == address(0) ||
            liquidityReceiver_ == address(0) ||
            factory_ == address(0)
        ) {
            revert ZeroAddress();
        }

        if (initialSupply_ == 0) {
            revert InvalidSupply();
        }

        if (
            buyTaxBps_ > MAX_TAX_BPS ||
            sellTaxBps_ > MAX_TAX_BPS
        ) {
            revert InvalidTax();
        }

        uint256 totalDistribution =
            creatorShareBps_ +
            treasuryShareBps_ +
            liquidityShareBps_ +
            burnShareBps_;

        if (totalDistribution != BPS) {
            revert InvalidDistribution();
        }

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
        if (
            msg.sender != creator &&
            !(
                factoryConfigurationEnabled &&
                msg.sender == factory
            )
        ) {
            revert NotConfigurator();
        }

        _;
    }

    function decimals() public pure override returns (uint8) {
        return 18;
    }

    function setTradingVenue(
        address venue,
        bool enabled
    ) external onlyConfigurator {
        if (venue == address(0)) {
            revert ZeroAddress();
        }

        isTradingVenue[venue] = enabled;

        emit TradingVenueUpdated(venue, enabled);
    }

    function setTaxFreeTransfer(
        address from,
        address to,
        bool enabled
    ) external onlyConfigurator {
        if (
            from == address(0) ||
            to == address(0)
        ) {
            revert ZeroAddress();
        }

        isTaxFreeTransfer[from][to] = enabled;

        emit TaxFreeTransferUpdated(from, to, enabled);
    }

    function disableFactoryConfiguration() external {
        if (
            msg.sender != creator &&
            msg.sender != factory
        ) {
            revert NotConfigurator();
        }

        if (!factoryConfigurationEnabled) {
            revert FactoryConfigurationAlreadyDisabled();
        }

        factoryConfigurationEnabled = false;

        emit FactoryConfigurationDisabled();
    }

    function totalTaxCollected()
        external
        view
        returns (uint256)
    {
        return totalBuyTaxCollected + totalSellTaxCollected;
    }

    function calculateBuyTax(
        uint256 amount
    ) external view returns (uint256) {
        return Math.mulDiv(amount, buyTaxBps, BPS);
    }

    function calculateSellTax(
        uint256 amount
    ) external view returns (uint256) {
        return Math.mulDiv(amount, sellTaxBps, BPS);
    }

    function calculateDistribution(
        uint256 taxAmount
    )
        external
        view
        returns (
            uint256 creatorAmount,
            uint256 treasuryAmount,
            uint256 liquidityAmount,
            uint256 burnAmount
        )
    {
        creatorAmount = Math.mulDiv(
            taxAmount,
            creatorShareBps,
            BPS
        );

        treasuryAmount = Math.mulDiv(
            taxAmount,
            treasuryShareBps,
            BPS
        );

        liquidityAmount = Math.mulDiv(
            taxAmount,
            liquidityShareBps,
            BPS
        );

        // Assign rounding remainder to the burn amount.
        burnAmount =
            taxAmount -
            creatorAmount -
            treasuryAmount -
            liquidityAmount;
    }

    function _update(
        address from,
        address to,
        uint256 value
    ) internal override {
        // Minting and burning are never taxed.
        if (from == address(0) || to == address(0)) {
            super._update(from, to, value);
            return;
        }

        // Exact transfer pairs can be exempted.
        if (isTaxFreeTransfer[from][to]) {
            super._update(from, to, value);
            return;
        }

        bool fromIsVenue = isTradingVenue[from];
        bool toIsVenue = isTradingVenue[to];

        // Wallet-to-wallet transfers are not taxed.
        if (!fromIsVenue && !toIsVenue) {
            super._update(from, to, value);
            return;
        }

        // Venue-to-venue transfers are not taxed.
        if (fromIsVenue && toIsVenue) {
            super._update(from, to, value);
            return;
        }

        // Venue -> wallet is a buy.
        if (fromIsVenue && !toIsVenue) {
            _transferWithTax(
                from,
                to,
                value,
                buyTaxBps,
                true
            );

            return;
        }

        // Wallet -> venue is a sell.
        _transferWithTax(
            from,
            to,
            value,
            sellTaxBps,
            false
        );
    }

    function _transferWithTax(
        address from,
        address to,
        uint256 amount,
        uint256 taxBps,
        bool isBuy
    ) internal {
        uint256 taxAmount = Math.mulDiv(
            amount,
            taxBps,
            BPS
        );

        uint256 amountAfterTax = amount - taxAmount;

        if (taxAmount == 0) {
            super._update(from, to, amount);
            return;
        }

        (
            uint256 creatorAmount,
            uint256 treasuryAmount,
            uint256 liquidityAmount,
            uint256 burnAmount
        ) = _calculateDistribution(taxAmount);

        // Transfer the user's net amount.
        super._update(
            from,
            to,
            amountAfterTax
        );

        // Distribute the tax.
        if (creatorAmount > 0) {
            super._update(
                from,
                creator,
                creatorAmount
            );
        }

        if (treasuryAmount > 0) {
            super._update(
                from,
                treasury,
                treasuryAmount
            );
        }

        if (liquidityAmount > 0) {
            super._update(
                from,
                liquidityReceiver,
                liquidityAmount
            );
        }

        // Burn the remaining tax allocation.
        if (burnAmount > 0) {
            super._update(
                from,
                address(0),
                burnAmount
            );

            totalBurned += burnAmount;
        }

        if (isBuy) {
            totalBuyTaxCollected += taxAmount;
        } else {
            totalSellTaxCollected += taxAmount;
        }

        emit TaxCollected(
            from,
            to,
            isBuy,
            taxAmount,
            creatorAmount,
            treasuryAmount,
            liquidityAmount,
            burnAmount
        );
    }

    function _calculateDistribution(
        uint256 taxAmount
    )
        internal
        view
        returns (
            uint256 creatorAmount,
            uint256 treasuryAmount,
            uint256 liquidityAmount,
            uint256 burnAmount
        )
    {
        creatorAmount = Math.mulDiv(
            taxAmount,
            creatorShareBps,
            BPS
        );

        treasuryAmount = Math.mulDiv(
            taxAmount,
            treasuryShareBps,
            BPS
        );

        liquidityAmount = Math.mulDiv(
            taxAmount,
            liquidityShareBps,
            BPS
        );

        burnAmount =
            taxAmount -
            creatorAmount -
            treasuryAmount -
            liquidityAmount;
    }
}