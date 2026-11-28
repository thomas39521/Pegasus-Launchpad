# Pegasus Launchpad v2

A full-stack token launchpad foundation with a polished, animated DeFi frontend, Solidity/Foundry contracts, Express/Prisma backend, and Supabase/Vercel deployment configuration.

## Frontend

The v2 UI includes:
- Landing page
- Explore/search/filter page
- Animated token cards and token icons
- Token detail/trading interface
- Create Token wizard
- Tokenomics split-bar + allocation sliders
- Bonding curve configuration + preview
- Presales
- Vesting timeline
- Portfolio
- Activity
- Leaderboard
- Creator dashboard
- Documentation

The UI is responsive and uses CSS-only animation/interaction patterns so it does not require a UI framework. Wallet/contract wiring remains environment-dependent and must be connected to the deployed contract registry before production use.

## Stack

- Next.js 15 / React 19
- Wagmi + Viem
- Solidity 0.8.24 / Foundry
- Express / TypeScript
- Prisma / PostgreSQL
- Supabase PostgreSQL
- Vercel frontend deployment

## Important

This package is a development foundation, not a security-audited production protocol. Replace placeholder deployment addresses, configure environment variables, deploy contracts, run database migrations, connect the frontend transaction hooks, and test the complete flow on Sepolia before mainnet use.
