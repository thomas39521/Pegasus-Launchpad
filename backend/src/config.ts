import dotenv from 'dotenv';
import { z } from 'zod';

dotenv.config({ path: '.env.local' });
dotenv.config();

const envSchema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  PORT: z.coerce.number().int().min(1).max(65535).default(4000),
  DATABASE_URL: z.string().min(1),
  DIRECT_URL: z.string().optional(),
  CHAIN_ID: z.coerce.number().int().positive().default(11155111),
  RPC_URL: z.string().url(),
  FACTORY_ADDRESS: z.string()
    .regex(/^0x[a-fA-F0-9]{40}$/, 'FACTORY_ADDRESS must be a valid EVM address.')
    .refine(address => address.toLowerCase() !== '0x0000000000000000000000000000000000000000', 'FACTORY_ADDRESS must not be the zero address.'),
  FRONTEND_URL: z.string().default('http://localhost:3000'),
  INDEXER_START_BLOCK: z.coerce.bigint().nonnegative().default(0n),
  INDEXER_CONFIRMATIONS: z.coerce.bigint().nonnegative().optional(),
  INDEXER_POLL_INTERVAL_MS: z.coerce.number().int().min(1000).default(10000),
});

const parsed = envSchema.safeParse(process.env);
if (!parsed.success) {
  console.error('[config] invalid environment configuration');
  for (const issue of parsed.error.issues) {
    console.error(`[config] ${issue.path.join('.') || 'environment'}: ${issue.message}`);
  }
  throw new Error('Backend configuration is invalid.');
}

export const config = {
  ...parsed.data,
  INDEXER_CONFIRMATIONS: parsed.data.INDEXER_CONFIRMATIONS ?? (parsed.data.CHAIN_ID === 31337 ? 0n : 3n),
};
