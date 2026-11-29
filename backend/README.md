# Pegasus Backend

The backend is a read-only API and a separate EVM event indexer. Wallet-signed contract transactions stay in the frontend; the backend does not hold user keys or submit transactions.

## Setup

1. Copy `backend/.env.example` to `backend/.env` for local work, then set `DATABASE_URL` and `DIRECT_URL` to a reachable PostgreSQL database you control. Prisma CLI reads `.env`; the API also reads `.env.local` if present. For hosted deployments, configure these variables in the host's secret environment settings instead. `FACTORY_ADDRESS` must be deployed on the chain reported by `RPC_URL`; `CHAIN_ID` must match that chain.
2. From the repository root, install workspace dependencies with `npm install`.
3. Generate the Prisma client and apply the schema to a development database:

   ```bash
   npm run db:generate --workspace=@pegasus/backend
   npm run db:push --workspace=@pegasus/backend
   ```

4. Run the HTTP API and indexer in separate processes:

   ```bash
   npm run dev:backend
   npm run dev:indexer --workspace=@pegasus/backend
   ```

The API listens on `PORT` (default `4000`). The indexer persists a block checkpoint and scans confirmed blocks in bounded, idempotent ranges. Run one indexer worker per chain/database. For Vercel, host the API and indexer as separate services on an external host with a managed PostgreSQL database; do not run the polling indexer in a serverless function.
For local Anvil (`CHAIN_ID=31337`), confirmation depth defaults to `0` so project state is available immediately. Other chains default to `3`; set `INDEXER_CONFIRMATIONS` to override either default.

For Sepolia, set `CHAIN_ID=11155111`; for Ethereum Mainnet, set `CHAIN_ID=1`. Each deployment needs its own matching `RPC_URL`, `FACTORY_ADDRESS`, and `INDEXER_START_BLOCK`. Build with `npm run db:generate --workspace=@pegasus/backend` and `npm run build --workspace=@pegasus/backend`; start the API with `npm run start --workspace=@pegasus/backend` and the persistent worker with `npm run start:indexer --workspace=@pegasus/backend`. Run a separate API and one indexer worker per chain, preferably with a separate database for each.

## API

All routes are prefixed with `/api/v1`.

- `GET /health` — liveness and configured chain ID.
- `GET /ready` — readiness check including database connectivity.
- `GET /projects?page=1&limit=20` — projects with pagination; supports `search`, `creator`, `initialized`, and `graduated` filters.
- `GET /leaderboard?page=1&limit=20` — projects ranked by indexed lifetime trade volume.
- `GET /projects/:id` — lookup by project ID, token symbol, or token address.
- `GET /projects/:id/trades?page=1&limit=20` — indexed trades for a project.
- `GET /activity?page=1&limit=20` — indexed events; supports `projectId` and `eventName` filters.

Pagination is capped at 100 items per request. Addresses are stored lowercase and blockchain integers are serialized as decimal strings.
Project responses include `name` and `symbol` aliases for the indexed `tokenName` and `tokenSymbol` fields.

`FRONTEND_URL` accepts a comma-separated exact-origin allowlist, for example the production Vercel domain and a stable preview alias. Requests with no `Origin` header are allowed for non-browser clients; browser origins not on the list are rejected.

## Data and operations

The API reads indexed PostgreSQL data only; it does not fabricate sample projects when the database is empty. The indexer stores factory creation/initialization events, curve buy/sell/graduation events, project metadata, and trade records. Retrying a range is safe because records are upserted by chain, transaction hash, and log index.

Artwork uploads are handled by the Next.js `/api/token-artwork` route, not this API. That route sends the image to Pinata V3 using a server-side `PINATA_JWT`; the backend indexes the resulting `ipfs://` URI from the factory event and does not receive image bytes.

Configure database backups, RPC availability monitoring, worker restarts, and a deployment-specific start block before production. The indexer uses confirmation depth to reduce shallow-reorg exposure; it does not automatically roll back deep reorganizations.
