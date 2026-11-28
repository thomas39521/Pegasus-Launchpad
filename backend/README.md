# Pegasus Backend

Express API + Viem indexer + Prisma/PostgreSQL.

The backend does not receive or store token image bytes. Token artwork is uploaded from the frontend to IPFS with a short-lived signed provider URL. The indexer stores the resulting `ipfs://` URI from `ProjectCreated` and indexes on-chain project/trade events.

Run `npm run db:generate`, configure Supabase URLs, then `npm run db:push` and `npm run dev`.
For a continuous indexer worker, use `npm run indexer` as a separate long-running service rather than an unbounded Vercel function.
