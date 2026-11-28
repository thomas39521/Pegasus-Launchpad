# Pegasus Contracts

Foundry project for the existing Pegasus Launchpad protocol.

Main lifecycle:
LaunchpadFactory -> LaunchToken + BondingCurve -> graduation -> liquidity management/locking.

`LaunchToken.imageURI()` is an on-chain property. The factory only accepts an `ipfs://` URI and writes it once while factory configuration is enabled; factory configuration is disabled after project setup.

Run `forge test` after installing the OpenZeppelin and forge-std libraries.
