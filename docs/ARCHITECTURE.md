# Pegasus Launchpad Architecture

- Foundry contracts live under `contracts/`.
- Next.js frontend is deployable to Vercel.
- Express/TypeScript backend is a separate Node service and uses Supabase PostgreSQL through Prisma.
- Wallets sign transactions client-side; the backend is read/indexing oriented.
- A production indexer should run as a bounded worker or scheduled job and persist its cursor in `IndexerState`.

This package is a development integration baseline, not an audited production deployment.
