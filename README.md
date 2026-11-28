# Pegasus Launchpad

A Foundry-based Solidity launchpad project (Solidity 0.8.24) containing token
creation, bonding-curve trading, DEX liquidity migration, fixed-price sales,
allocation, vesting, treasury management, and a local mock DEX for tests.

> **Development status:** This is a learning/development codebase, not an audited
> or production-ready protocol. Do not deploy it with real funds until the full
> build and test suite passes in your environment and the contracts receive an
> independent security review.

## Requirements

- Foundry (`forge`, `cast`, `anvil`)
- Solidity compiler 0.8.24 (Foundry can install/manage it)
- Dependencies included under `lib/`:
  - OpenZeppelin Contracts
  - forge-std

## Quick start

From the project root:

```bash
forge build
forge test -vv
```

Run focused tests:

```bash
forge test --match-contract LaunchpadFactoryTest -vv
forge test --match-contract BondingCurveTest -vv
forge test --match-contract GraduationMigrationIntegrationTest -vv
forge test --match-contract LiquidityManagerTest -vv
forge test --match-contract LaunchTokenTaxTest -vv
```

Run invariant tests (if supported by the installed Foundry version):

```bash
forge test --match-path "test/*Invariant.t.sol" -vv
```

## Main architecture

### 1. Project creation

`src/LaunchpadFactory.sol`

The factory accepts a `ProjectConfig` struct and deploys:
- a project `LaunchToken`
- a `BondingCurve` paired with the factory's immutable payment token

It configures the bonding curve as the token's initial trading venue, sets the
graduation controller and liquidity manager, and records project metadata.
Creators initialize their curve reserves through `initializeProject`.

### 2. Token and taxes

`src/LaunchToken.sol`

ERC-20 token with:
- initial buy/sell taxes (constructor cap: 5%)
- post-graduation buy, sell, and optional wallet-transfer tax configuration
- tax distribution among creator, treasury, liquidity receiver, and burn
- trading venue classification
- explicit tax-free transfer pairs for setup and reserve migration

Post-graduation tax updates are creator-controlled and each configured tax is
capped at 10%. The graduation state is read from the configured bonding curve.
The DEX pair is registered as a trading venue by `LiquidityManager` after pair
creation. The registration call is `registerTradingVenue(address)`.

### 3. Bonding curve

`src/BondingCurve.sol`

Provides:
- reserve initialization
- buy/sell quotes and execution
- curve fee calculation
- token-tax-aware reserve accounting
- automatic graduation when the payment reserve reaches its target
- owner graduation function
- one-time reserve migration callable only by the configured liquidity manager

### 4. DEX liquidity migration

`src/LiquidityManager.sol`

The owner configures a V2-compatible router, factory, LP locker, slippage
tolerance, and LP handling policy. Approved graduated curves can be migrated.
The manager:
1. pulls the curve's reserves,
2. finds or creates and verifies the pair,
3. registers the pair as a trading venue on the launch token,
4. calculates expected liquidity amounts from the pair's current reserve ratio,
5. adds liquidity with minimum-amount checks,
6. locks LP tokens or sends them to the dead address,
7. records the migration.

`src/interfaces/IUniswapV2.sol` contains the V2 interfaces.
`src/mocks/MockV2Factory.sol`, `MockV2Pair.sol`, and `MockV2Router.sol` are
simplified local test doubles. They are **not** production DEX implementations
and do not implement swaps or the complete Uniswap V2 protocol.

### 5. Sales, allocation, and vesting

The repository contains two related sale/allocation paths:
- `Sale.sol` and `Allocation.sol`: fixed-price sale and manually managed user allocations.
- `TokenSale.sol` and `AllocationManager.sol`: request-based sale with pro-rata
  allocation finalization and refund/claim accounting.

These are separate implementations in the current codebase, not a single
unified sale subsystem. Review the tests and choose one architecture before
connecting them to a production frontend/backend.

`Vesting.sol` manages funded vesting schedules, cliffs, TGE unlocks, claims,
and revocation where configured.

### 6. Treasury and LP custody

- `Treasury.sol`: payment-token deposits and authorized, bounded withdrawals.
- `LPTokenLocker.sol`: multi-lock LP custody with beneficiary unlocks.
- `LiquidityLocker.sol`: a separate single-lock implementation.

The two LP lockers are distinct designs; `LiquidityManager` currently expects
the multi-lock interface implemented by `LPTokenLocker`.

## Important deployment wiring

For each project created through `LaunchpadFactory`:
- The factory's payment token must be a real ERC-20 contract.
- The `liquidityManager` address supplied in `ProjectConfig` must be the
  deployed manager configured for the intended DEX.
- The manager owner must approve the new curve before migration.
- The token must point to the curve as its graduation controller.
- The curve must point to the same liquidity manager used by the factory.
- The manager's router must report the configured factory.
- The LP locker must implement `lock(lpToken, amount, beneficiary, unlockTime)`.

A deployment script in `script/Deploy.s.sol` is only a simple local example
that deploys MockUSDC and one LaunchToken. It is **not** a complete deployment
of the factory, DEX, manager, treasury, sale, allocation, and vesting system.

## Current integration fix in this package

`LiquidityManager` previously attempted to call
`LaunchToken.registerLiquidityPair(address)`, but the actual token contract
exposes `registerTradingVenue(address)`. This package aligns the manager and
its test doubles to the actual `LaunchToken` interface. The pair is registered
as a venue after graduation, and the manager-to-pair transfer is configured
tax-free by `LaunchToken`.

## Before using real funds

At minimum:
- run `forge build` and the complete `forge test -vv` suite locally;
- resolve every failing test and compiler warning that affects behavior;
- add tests using the exact production `LaunchToken` in the real factory-to-DEX
  lifecycle, including buys, sells, liquidity addition, and post-graduation tax;
- review token tax edge cases and the economics of tax transfers during swaps;
- test pre-existing pair reserves, non-standard ERC-20 behavior, and router
  failures;
- add access-control handover, multisig/timelock controls, pause/recovery
  policies, and deployment verification as appropriate;
- obtain an independent smart-contract audit.

Do not treat a successful local mock test as proof of production DEX safety.
