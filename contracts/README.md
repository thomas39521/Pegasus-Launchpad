# Pegasus Contracts

Foundry project for the existing Pegasus Launchpad protocol.

Main lifecycle:
LaunchpadFactory -> LaunchToken + BondingCurve -> graduation -> liquidity management/locking.

`LaunchToken.imageURI()` is an on-chain property. The factory only accepts an `ipfs://` URI and writes it once while factory configuration is enabled; factory configuration is disabled after project setup.

Run `forge test` after installing the OpenZeppelin and forge-std libraries.

## Testnet deployment

`script/DeployLaunchpad.s.sol` deploys a test-only `MockUSDC` and a `LaunchpadFactory` that uses it as the payment token. It can be used on Anvil or Sepolia. The mock token has an unrestricted mint function and must never be treated as a production stablecoin or deployed to mainnet.

From this directory, deploy with a Foundry keystore account and a Sepolia RPC URL supplied through the shell:

```powershell
forge script script/DeployLaunchpad.s.sol:DeployLaunchpad --rpc-url $env:SEPOLIA_RPC_URL --broadcast --account YOUR_FOUNDRY_KEYSTORE
```

Keep the deployer key in Foundry's local keystore; do not put it in project environment files, Vercel variables, or source control. Record the deployed factory, payment-token addresses, and factory deployment block for the frontend and indexer configuration.

## Ethereum Mainnet factory deployment

`script/DeployMainnetFactory.s.sol` only runs on chain ID 1. It reads `PAYMENT_TOKEN_ADDRESS` from the local environment, verifies that the address contains contract code, and deploys a factory using that existing ERC-20. It does not deploy a payment token. Verify the token address and decimals independently before proceeding.

Deploy only after independent contract review and production-readiness checks:

```powershell
$env:MAINNET_RPC_URL = "https://<your-mainnet-rpc>"
$env:PAYMENT_TOKEN_ADDRESS = "0x<verified-mainnet-payment-token>"
forge script script/DeployMainnetFactory.s.sol:DeployMainnetFactory --rpc-url $env:MAINNET_RPC_URL --broadcast --account YOUR_FOUNDRY_KEYSTORE
```

This deployment is irreversible, and the protocol has not been audited. Never use a deployer key in Vercel or source control. Configure only the public factory/payment-token addresses in Vercel after verifying the deployment.
