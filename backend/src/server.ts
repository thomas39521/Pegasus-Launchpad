import express, { type ErrorRequestHandler } from 'express';
import helmet from 'helmet';
import { z } from 'zod';
import { config } from './config';
import { prisma } from './db';

const app = express();
const allowedOrigins = new Set(config.FRONTEND_URL.split(',').map(origin => origin.trim()).filter(Boolean));

app.disable('x-powered-by');
app.use(helmet());
app.use((req, res, next) => {
  const origin = req.get('origin');
  if (origin && !allowedOrigins.has(origin)) {
    res.status(403).json({ error: { code: 'ORIGIN_NOT_ALLOWED', message: 'Origin is not allowed by CORS.' } });
    return;
  }
  if (origin) {
    res.setHeader('Access-Control-Allow-Origin', origin);
    res.vary('Origin');
  }
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Methods', 'GET, HEAD, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.sendStatus(204);
    return;
  }
  next();
});
app.use(express.json({ limit: '32kb' }));

const paginationSchema = z.object({
  page: z.coerce.number().int().min(1).default(1),
  limit: z.coerce.number().int().min(1).max(100).default(20),
});

const projectsQuerySchema = paginationSchema.extend({
  search: z.string().trim().max(100).optional(),
  creator: z.string().regex(/^0x[a-fA-F0-9]{40}$/).optional(),
  initialized: z.enum(['true', 'false']).transform(value => value === 'true').optional(),
  graduated: z.enum(['true', 'false']).transform(value => value === 'true').optional(),
});

const activityQuerySchema = paginationSchema.extend({
  projectId: z.string().trim().max(100).optional(),
  eventName: z.string().trim().max(80).optional(),
});

function respondWithJson(res: express.Response, value: unknown) {
  res.json(JSON.parse(JSON.stringify(value, (_key, item: unknown) =>
    typeof item === 'bigint' ? item.toString() : item
  )));
}

function serializeProject<T extends {
  tokenName: string | null;
  tokenSymbol: string | null;
}>(project: T) {
  return {
    ...project,
    name: project.tokenName,
    symbol: project.tokenSymbol,
  };
}

app.get('/api/v1', (_req, res) => {
  res.json({ name: 'Pegasus Launchpad API', version: '1.0.0', chainId: config.CHAIN_ID });
});

app.get('/api/v1/health', (_req, res) => {
  res.json({ ok: true, chainId: config.CHAIN_ID });
});

app.get('/api/v1/ready', async (_req, res) => {
  try {
    await prisma.$queryRaw`SELECT 1`;
    res.json({ ok: true, database: 'connected', chainId: config.CHAIN_ID });
  } catch (error) {
    console.error('[api] database readiness check failed', error);
    res.status(503).json({ ok: false, database: 'unavailable', chainId: config.CHAIN_ID });
  }
});

app.get('/api/v1/projects', async (req, res, next) => {
  const parsed = projectsQuerySchema.safeParse(req.query);
  if (!parsed.success) {
    res.status(400).json({ error: { code: 'INVALID_QUERY', message: parsed.error.issues[0]?.message ?? 'Invalid query parameters.' } });
    return;
  }

  const { page, limit, search, creator, initialized, graduated } = parsed.data;
  const where = {
    chainId: config.CHAIN_ID,
    ...(creator ? { creator: creator.toLowerCase() } : {}),
    ...(initialized === undefined ? {} : { initialized }),
    ...(graduated === undefined ? {} : { graduated }),
    ...(search ? {
      OR: [
        { tokenName: { contains: search, mode: 'insensitive' as const } },
        { tokenSymbol: { contains: search, mode: 'insensitive' as const } },
        { tokenAddress: { equals: search.toLowerCase() } },
      ],
    } : {}),
  };

  try {
    const [total, items] = await prisma.$transaction([
      prisma.project.count({ where }),
      prisma.project.findMany({
        where,
        orderBy: [{ createdBlock: 'desc' }, { projectId: 'desc' }],
        skip: (page - 1) * limit,
        take: limit,
      }),
    ]);
    respondWithJson(res, { page, limit, total, items: items.map(serializeProject) });
  } catch (error) {
    next(error);
  }
});

app.get('/api/v1/leaderboard', async (req, res, next) => {
  const parsed = paginationSchema.safeParse(req.query);
  if (!parsed.success) {
    res.status(400).json({ error: { code: 'INVALID_QUERY', message: parsed.error.issues[0]?.message ?? 'Invalid query parameters.' } });
    return;
  }

  const { page, limit } = parsed.data;
  const where = { chainId: config.CHAIN_ID };
  try {
    const [total, items] = await prisma.$transaction([
      prisma.project.count({ where }),
      prisma.$queryRaw<Array<{
        projectId: string;
        name: string | null;
        symbol: string | null;
        tokenAddress: string;
        bondingCurveAddress: string;
        imageURI: string;
        initialPaymentLiquidity: string;
        graduationTarget: string;
        initialized: boolean;
        graduated: boolean;
        volume: string;
        tradeCount: number;
      }>>`
        SELECT
          p."projectId",
          p."tokenName" AS "name",
          p."tokenSymbol" AS "symbol",
          p."tokenAddress",
          p."bondingCurveAddress",
          p."imageURI",
          p."initialPaymentLiquidity",
          p."graduationTarget",
          p."initialized",
          p."graduated",
          COALESCE(SUM(t."paymentAmount"::numeric), 0)::text AS "volume",
          COUNT(t."id")::int AS "tradeCount"
        FROM "Project" p
        LEFT JOIN "Trade" t
          ON t."chainId" = p."chainId" AND t."projectId" = p."projectId"
        WHERE p."chainId" = ${config.CHAIN_ID}
        GROUP BY p."id"
        ORDER BY COALESCE(SUM(t."paymentAmount"::numeric), 0) DESC,
          p."createdBlock" DESC NULLS LAST,
          p."projectId" DESC
        LIMIT ${limit} OFFSET ${(page - 1) * limit}
      `,
    ]);
    respondWithJson(res, { page, limit, total, items });
  } catch (error) {
    next(error);
  }
});

app.get('/api/v1/projects/:id', async (req, res, next) => {
  const identifier = req.params.id;
  try {
    const project = await prisma.project.findFirst({
      where: {
        chainId: config.CHAIN_ID,
        OR: [
          { projectId: identifier },
          { tokenSymbol: { equals: identifier, mode: 'insensitive' } },
          { tokenAddress: { equals: identifier.toLowerCase() } },
        ],
      },
    });
    if (!project) {
      res.status(404).json({ error: { code: 'PROJECT_NOT_FOUND', message: 'Project not found.' } });
      return;
    }
    respondWithJson(res, serializeProject(project));
  } catch (error) {
    next(error);
  }
});

app.get('/api/v1/projects/:id/trades', async (req, res, next) => {
  const parsed = paginationSchema.safeParse(req.query);
  if (!parsed.success) {
    res.status(400).json({ error: { code: 'INVALID_QUERY', message: parsed.error.issues[0]?.message ?? 'Invalid query parameters.' } });
    return;
  }

  const { page, limit } = parsed.data;
  try {
    const project = await prisma.project.findFirst({
      where: {
        chainId: config.CHAIN_ID,
        OR: [
          { projectId: req.params.id },
          { tokenSymbol: { equals: req.params.id, mode: 'insensitive' } },
          { tokenAddress: { equals: req.params.id.toLowerCase() } },
        ],
      },
      select: { projectId: true },
    });
    if (!project) {
      res.status(404).json({ error: { code: 'PROJECT_NOT_FOUND', message: 'Project not found.' } });
      return;
    }

    const where = { chainId: config.CHAIN_ID, projectId: project.projectId };
    const [total, items] = await prisma.$transaction([
      prisma.trade.count({ where }),
      prisma.trade.findMany({
        where,
        orderBy: [{ blockNumber: 'desc' }, { logIndex: 'desc' }],
        skip: (page - 1) * limit,
        take: limit,
      }),
    ]);
    respondWithJson(res, { page, limit, total, items });
  } catch (error) {
    next(error);
  }
});

app.get('/api/v1/activity', async (req, res, next) => {
  const parsed = activityQuerySchema.safeParse(req.query);
  if (!parsed.success) {
    res.status(400).json({ error: { code: 'INVALID_QUERY', message: parsed.error.issues[0]?.message ?? 'Invalid query parameters.' } });
    return;
  }

  const { page, limit, projectId, eventName } = parsed.data;
  const where = {
    chainId: config.CHAIN_ID,
    ...(projectId ? { projectId } : {}),
    ...(eventName ? { eventName } : {}),
  };
  try {
    const [total, items] = await prisma.$transaction([
      prisma.chainEvent.count({ where }),
      prisma.chainEvent.findMany({
        where,
        orderBy: [{ blockNumber: 'desc' }, { logIndex: 'desc' }],
        skip: (page - 1) * limit,
        take: limit,
      }),
    ]);
    respondWithJson(res, { page, limit, total, items });
  } catch (error) {
    next(error);
  }
});

app.use((_req, res) => {
  res.status(404).json({ error: { code: 'NOT_FOUND', message: 'Endpoint not found.' } });
});

const errorHandler: ErrorRequestHandler = (error, _req, res, _next) => {
  console.error('[api]', error);
  res.status(500).json({ error: { code: 'INTERNAL_ERROR', message: 'An unexpected server error occurred.' } });
};
app.use(errorHandler);

const server = app.listen(config.PORT, () => {
  console.log(`Pegasus API listening on port ${config.PORT}`);
});

async function shutdown(signal: string) {
  console.log(`[api] received ${signal}; shutting down`);
  server.close(async error => {
    if (error) {
      console.error('[api] failed to close HTTP server', error);
      process.exitCode = 1;
    }
    try {
      await prisma.$disconnect();
    } catch (disconnectError) {
      console.error('[api] failed to disconnect from database', disconnectError);
      process.exitCode = 1;
    }
  });
}

process.once('SIGINT', () => void shutdown('SIGINT'));
process.once('SIGTERM', () => void shutdown('SIGTERM'));

export { app };
