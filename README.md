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

## Deployment
`vercel.json` is configured for the Next.js frontend. For production, use Supabase PostgreSQL for persistence and a persistent worker/service for a continuous blockchain indexer; do not run an infinite polling loop inside a Vercel serverless function.

## Important
The UI is designed to be immediately viewable with demo data. Wallet writes, real contract addresses, indexer persistence and production authorization must be connected and tested against deployed contracts before real funds are used. This package is not an audited protocol.
