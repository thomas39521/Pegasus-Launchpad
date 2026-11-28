import 'dotenv/config';
import { z } from 'zod';

const envSchema = z.object({
  NODE_ENV: z.string().default('development'),
  PORT: z.coerce.number().default(4000),
  DATABASE_URL: z.string().min(1),
  DIRECT_URL: z.string().optional(),
  CHAIN_ID: z.coerce.number().default(11155111),
  RPC_URL: z.string().url(),
  FACTORY_ADDRESS: z.string().regex(/^0x[a-fA-F0-9]{40}$/),
  FRONTEND_URL: z.string().default('http://localhost:3000'),
  INDEXER_START_BLOCK: z.coerce.bigint().default(0n),
  INDEXER_CONFIRMATIONS: z.coerce.bigint().default(3n),
  INDEXER_POLL_INTERVAL_MS: z.coerce.number().default(10000),
});
export const config = envSchema.parse(process.env);
