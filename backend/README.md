# Pegasus Backend

The backend is a read-only API and a separate EVM event indexer. Wallet-signed contract transactions stay in the frontend; the backend does not hold user keys or submit transactions.

## Setup

1. Copy `.env.example` to `.env` and set `DATABASE_URL`, `DIRECT_URL`, `RPC_URL`, `FACTORY_ADDRESS`, and `INDEXER_START_BLOCK` for the target deployment. `FACTORY_ADDRESS` must be a deployed factory, and `CHAIN_ID` must match the RPC.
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

The API listens on `PORT` (default `4000`). The indexer persists a block checkpoint and scans confirmed blocks in bounded, idempotent ranges. Run one indexer worker per chain/database. For production, use a persistent worker process and a managed PostgreSQL database; do not run the indexer in a serverless function.
For local Anvil (`CHAIN_ID=31337`), confirmation depth defaults to `0` so project state is available immediately. Other chains default to `3`; set `INDEXER_CONFIRMATIONS` to override either default.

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

`FRONTEND_URL` accepts a comma-separated origin allowlist. Requests with no `Origin` header are allowed for non-browser clients; browser origins not on the list are rejected.

## Data and operations

The API reads indexed PostgreSQL data only; it does not fabricate sample projects when the database is empty. The indexer stores factory creation/initialization events, curve buy/sell/graduation events, project metadata, and trade records. Retrying a range is safe because records are upserted by chain, transaction hash, and log index.

Artwork bytes are uploaded directly from the frontend to IPFS using the short-lived provider upload URL. The backend indexes the resulting `ipfs://` URI from the factory event and never handles image bytes.

Configure database backups, RPC availability monitoring, worker restarts, and a deployment-specific start block before production. The indexer uses confirmation depth to reduce shallow-reorg exposure; it does not automatically roll back deep reorganizations.
