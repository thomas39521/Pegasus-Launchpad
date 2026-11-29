import { prisma } from './db';
import { runIndexer } from './indexer';

let stopping = false;
process.once('SIGINT', () => { stopping = true; });
process.once('SIGTERM', () => { stopping = true; });

void runIndexer(() => stopping)
  .finally(() => prisma.$disconnect())
  .catch(error => {
    console.error('[indexer] worker stopped unexpectedly', error);
    process.exitCode = 1;
  });
