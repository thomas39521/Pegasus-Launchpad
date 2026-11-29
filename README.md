# Pegasus Launchpad — Premium Fantasy DeFi Edition

This project is the visual/product version of Pegasus Launchpad built around the approved direction: a **clear, cinematic fantasy world** behind the real interface rather than a screenshot used as the UI.

## Visual system
- Custom Pegasus logo artwork in `frontend/public/assets/pegasus-logo.png`
- Cinematic fantasy background in `frontend/public/assets/pegasus-world.png`
- Large token-art cards with artwork occupying roughly half of each card
- Glassmorphism navigation, glowing actions, progress bars and animated hover states
- Responsive mobile navigation and wallet modal
- Reduced-motion support

## Frontend pages
- `/` — cinematic homepage
- `/explore` — token discovery
- `/create` — token creation/economics wizard
- `/token/peg` — token detail/trading experience
- `/portfolio` — wallet portfolio
- `/presales` — presales
- `/vesting` — vesting
- `/leaderboard` — market rankings
- `/dashboard` — creator studio
- `/settings` — permissions, tax policy and post-graduation state
- `/docs` — documentation hub

## Run locally
```bash
npm install
npm run dev:frontend
```

Open `http://localhost:3000`.

For local Anvil, copy `frontend/.env.example` to `frontend/.env.local` and `backend/.env.example` to `backend/.env`. Set both backend database URLs to a PostgreSQL database you control. The backend `.env` file is used by Prisma commands; do not commit either local environment file. The contract addresses in these examples are for the existing Anvil deployment and must be replaced after redeploying Anvil.

## Backend
The Express backend provides a read-only API and a separate EVM event indexer for projects, trades, activity, and leaderboard data. See [backend/README.md](./backend/README.md) for environment setup, database commands, and local Anvil configuration.

## Contracts
The Foundry contracts include the launchpad factory, bonding curve, token tax logic, and standalone sale, allocation, vesting, graduation, and liquidity modules. Run `forge test` from `contracts/` to execute contract tests. Contract source alone does not mean a module is deployed or connected to the frontend.

## Token artwork uploads
The create page accepts PNG, JPG, and WebP images up to 5 MB; 512 × 512 is recommended. Its Next.js API route validates the file and uploads it to public IPFS through Pinata V3 using `PINATA_JWT` on the server. For local work, set a newly generated, scoped key in `frontend/.env.local`; never reuse a key shared in logs or chat. On Vercel, configure it only after adding upload authentication and durable rate limiting; never use a `NEXT_PUBLIC_` variable for it. The route returns an `ipfs://` URI which the factory stores in the project record, token contract, and `ProjectCreated` event.

The upload endpoint has no wallet authentication or durable rate limiting. Do not configure a Pinata JWT on an unrestricted public deployment until those protections are added. The image bytes remain on IPFS; only their URI is stored by the contract.

## Vercel deployment
Keep Anvil configuration in local `frontend/.env.local`. Use **Sepolia for Vercel Preview** and **Ethereum Mainnet for Vercel Production**. Create a frontend Vercel project with Root Directory `frontend` and a backend API Vercel project with Root Directory `backend`. Set the frontend Build Command to `npm run build` and Output Directory to `.next`; both frontend and repository-root Vercel configs use these settings for the frontend project.

Set Preview variables to the Sepolia deployment:

```text
NEXT_PUBLIC_CHAIN_ID=11155111
NEXT_PUBLIC_SEPOLIA_RPC_URL=https://<your-sepolia-rpc>
NEXT_PUBLIC_FACTORY_ADDRESS=0x<sepolia-factory>
NEXT_PUBLIC_PAYMENT_TOKEN_ADDRESS=0x<sepolia-mock-usdc>
NEXT_PUBLIC_API_URL=https://<sepolia-api-host>/api/v1
```

Set Production variables to the separately deployed mainnet contracts and backend:

```text
NEXT_PUBLIC_CHAIN_ID=1
NEXT_PUBLIC_MAINNET_RPC_URL=https://<your-mainnet-rpc>
NEXT_PUBLIC_FACTORY_ADDRESS=0x<mainnet-factory>
NEXT_PUBLIC_PAYMENT_TOKEN_ADDRESS=0x<verified-mainnet-payment-token>
NEXT_PUBLIC_API_URL=https://<mainnet-api-host>/api/v1
```

`NEXT_PUBLIC_*` values are shipped to browsers. Use public RPC URLs with provider-key domain restrictions and quotas. Do not set the local `NEXT_PUBLIC_RPC_URL` on Vercel. Next.js reads these values at build time, so redeploy after changing them. Make sure Vercel Preview has only Sepolia values and Production has only mainnet values.

The Express API can run on Vercel as a serverless function; configure its Preview and Production environments with their matching database, chain, RPC, factory, and frontend origin. The persistent indexer worker must run on an always-on external host, with one worker and database per chain. Vercel functions cannot run the existing continuous polling worker. See [backend/README.md](./backend/README.md) and the in-app `/docs/vercel-deployment` guide for setup details.

`contracts/script/DeployLaunchpad.s.sol` deploys test-only MockUSDC and a factory on Anvil or Sepolia. `contracts/script/DeployMainnetFactory.s.sol` deploys only a factory on chain ID 1 using an existing ERC-20 payment token. Do not use MockUSDC on mainnet. Mainnet transaction support is opt-in through Vercel Production variables; this unaudited project is not ready for real funds until it receives independent security review and production hardening.

## Important
Anvil remains available for local wallet-signed creation and curve trading; Sepolia and Ethereum Mainnet are selected by deployment environment. Presales and vesting pages still contain demo data, liquidity migration is not wired into the frontend, and the protocol has not been audited. Do not advertise mainnet as production-ready or invite real-fund use before the required review and safeguards are complete.
