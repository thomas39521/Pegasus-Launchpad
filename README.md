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

## Backend
The Express backend provides a read-only API and a separate EVM event indexer for projects, trades, activity, and leaderboard data. See [backend/README.md](./backend/README.md) for environment setup, database commands, and local Anvil configuration.

## Contracts
The Foundry contracts include the launchpad factory, bonding curve, token tax logic, and standalone sale, allocation, vesting, graduation, and liquidity modules. Run `forge test` from `contracts/` to execute contract tests. Contract source alone does not mean a module is deployed or connected to the frontend.

## Token artwork uploads
The create page accepts PNG, JPG, and WebP images up to 5 MB; 512 × 512 is recommended, and other dimensions are shown without cropping. To enable decentralized uploads, set a Pinata API JWT with file-write permission in `frontend/.env.local` as `PINATA_JWT` (never use a `NEXT_PUBLIC_` variable for it). The server requests a short-lived, size- and MIME-restricted Pinata upload URL, then the browser uploads the image directly to public IPFS and receives an `ipfs://` URI. The factory stores this URI in the project record, token contract, and `ProjectCreated` event.

The upload endpoint is a development scaffold, not ready for unrestricted public production use: add wallet-based authorization and durable rate limiting before exposing the Pinata-backed endpoint. The create and curve-trading wallet flows are connected for a configured local Anvil deployment. Sepolia use still requires deployed factory and payment-token addresses configured for that chain. The image bytes remain on IPFS; only their URI is stored by the contract.

## Deployment
`vercel.json` is configured for the Next.js frontend. For production, use Supabase PostgreSQL for persistence and a persistent worker/service for a continuous blockchain indexer; do not run an infinite polling loop inside a Vercel serverless function.

## Important
The local Anvil setup supports wallet-signed project creation and bonding-curve trading, plus indexed project and trade data when the backend is configured. Presales and vesting pages still contain demo data, and liquidity migration is not wired into the frontend. This package is not audited or production-ready; never use real funds with the development setup.
