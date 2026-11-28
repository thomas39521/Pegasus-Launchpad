# Pegasus Launchpad

Pegasus is a full-stack DeFi token launchpad built around the existing Solidity architecture in this repository.

## Architecture

- `contracts/`: Foundry/Solidity source, lifecycle contracts, tests and deployment scripts.
- `backend/`: Express + Viem + Prisma blockchain indexer/API.
- `frontend/`: Next.js 16.4.6 application with the Pegasus glass/fantasy UI.
- `deployments/`: deployed contract registry.

## Token artwork

Every LaunchToken has an on-chain `imageURI` property.

The creation flow:

1. User selects an image.
2. Browser validates PNG/JPEG/WebP, exactly 512×512 pixels, maximum 2 MB.
3. Image is uploaded directly to the IPFS provider using a short-lived signed upload URL.
4. The resulting `ipfs://CID` is supplied to `LaunchpadFactory.createProject`.
5. The factory writes the URI into the newly deployed LaunchToken.
6. Explore, token detail and portfolio surfaces read/index that URI.
7. Supabase stores only the URI and blockchain/index data; it does not store image bytes.

## Development

```bash
npm install

# contracts
cd contracts
forge install
forge test

# backend
cd ../backend
npm run db:generate
npm run db:push
npm run dev

# frontend
cd ../frontend
npm run dev
```

Copy `.env.example` files to local env files and provide your Sepolia factory/payment-token addresses and Supabase/Pinata settings.

## Important

The project is a Sepolia development protocol, not an audited mainnet protocol. Economic parameters, DEX graduation/migration, indexer reorg handling and deployment operations require security review before real funds are used.
