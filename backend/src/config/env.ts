import "dotenv/config";
import { z } from "zod";
import { isAddress } from "viem";
export const env=z.object({NODE_ENV:z.enum(["development","production","test"]).default("development"),PORT:z.coerce.number().int().positive().default(4000),DATABASE_URL:z.string().min(1),DIRECT_URL:z.string().min(1),CHAIN_ID:z.coerce.number().int().positive(),RPC_URL:z.string().url(),FACTORY_ADDRESS:z.string().refine(v=>isAddress(v)&&v!=="0x0000000000000000000000000000000000000000","FACTORY_ADDRESS must be a non-zero address"),FRONTEND_URL:z.string().url(),INDEXER_START_BLOCK:z.coerce.bigint().default(0n),INDEXER_CONFIRMATIONS:z.coerce.number().int().min(0).default(3),INDEXER_POLL_INTERVAL_MS:z.coerce.number().int().positive().default(10000)}).parse(process.env);
