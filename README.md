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
The Express backend is a development/API foundation with project and activity endpoints. Supabase/Prisma configuration placeholders are included in `backend/.env.example`.

## Contracts
The included Foundry contracts demonstrate the launchpad factory and the tax-policy/graduation permission model. Replace the demo addresses and extend the contract set with the production deployment registry before mainnet use.

## Token artwork uploads
The create page accepts PNG, JPG, and WebP images up to 5 MB; 512 × 512 is recommended, and other dimensions are shown without cropping. To enable decentralized uploads, set a Pinata API JWT with file-write permission in `frontend/.env.local` as `PINATA_JWT` (never use a `NEXT_PUBLIC_` variable for it). The server requests a short-lived, size- and MIME-restricted Pinata upload URL, then the browser uploads the image directly to public IPFS and receives an `ipfs://` URI. The factory stores this URI in the project record, token contract, and `ProjectCreated` event.

The upload endpoint is a development scaffold, not ready for unrestricted public production use: add wallet-based authorization and durable rate limiting before exposing the Pinata-backed endpoint. The Sepolia factory address is empty and the create-page wallet transaction flow is not connected, so uploaded images are not yet passed into a launch transaction. Deploy the updated factory and wire the wallet transaction before claiming new tokens are created on-chain. The image bytes remain on IPFS; only their URI is stored by the contract.

## Deployment
`vercel.json` is configured for the Next.js frontend. For production, use Supabase PostgreSQL for persistence and a persistent worker/service for a continuous blockchain indexer; do not run an infinite polling loop inside a Vercel serverless function.

## Important
The UI is designed to be immediately viewable with demo data. Wallet writes, real contract addresses, indexer persistence and production authorization must be connected and tested against deployed contracts before real funds are used. This package is not an audited protocol.
