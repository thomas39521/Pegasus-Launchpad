import {
  createPublicClient,
  defineChain,
  getAddress,
  http,
  parseAbiItem,
  type Address,
  type Hash,
} from 'viem';
import { prisma } from './db';
import { config } from './config';

const chain = defineChain({
  id: config.CHAIN_ID,
  name: `Pegasus chain ${config.CHAIN_ID}`,
  nativeCurrency: { name: 'Ether', symbol: 'ETH', decimals: 18 },
  rpcUrls: { default: { http: [config.RPC_URL] } },
});
const publicClient = createPublicClient({ chain, transport: http(config.RPC_URL) });
const factory = getAddress(config.FACTORY_ADDRESS);

const createdEvent = parseAbiItem(
  'event ProjectCreated(uint256 indexed projectId,address indexed creator,address indexed token,address bondingCurve,address treasury,address liquidityReceiver,address liquidityManager,uint256 initialTokenSupply,uint256 initialPaymentLiquidity,uint256 graduationTarget,string imageURI)',
);
const initializedEvent = parseAbiItem(
  'event ProjectInitialized(uint256 indexed projectId,address indexed creator,address indexed bondingCurve,uint256 tokenAmount,uint256 paymentAmount)',
);
const boughtEvent = parseAbiItem(
  'event Bought(address indexed buyer,uint256 paymentAmount,uint256 grossTokenAmount,uint256 tokenTaxAmount,uint256 tokenAmountReceived,uint256 feeAmount)',
);
const soldEvent = parseAbiItem(
  'event Sold(address indexed seller,uint256 grossTokenAmount,uint256 netTokenAmount,uint256 paymentAmount,uint256 feeAmount)',
);
const graduatedEvent = parseAbiItem(
  'event Graduated(uint256 saleTokenReserve,uint256 paymentTokenReserve)',
);
const tokenMetadataAbi = [
  { type: 'function', name: 'name', stateMutability: 'view', inputs: [], outputs: [{ type: 'string' }] },
  { type: 'function', name: 'symbol', stateMutability: 'view', inputs: [], outputs: [{ type: 'string' }] },
  { type: 'function', name: 'buyTaxBps', stateMutability: 'view', inputs: [], outputs: [{ type: 'uint256' }] },
  { type: 'function', name: 'sellTaxBps', stateMutability: 'view', inputs: [], outputs: [{ type: 'uint256' }] },
  { type: 'function', name: 'creatorShareBps', stateMutability: 'view', inputs: [], outputs: [{ type: 'uint256' }] },
  { type: 'function', name: 'treasuryShareBps', stateMutability: 'view', inputs: [], outputs: [{ type: 'uint256' }] },
  { type: 'function', name: 'liquidityShareBps', stateMutability: 'view', inputs: [], outputs: [{ type: 'uint256' }] },
  { type: 'function', name: 'burnShareBps', stateMutability: 'view', inputs: [], outputs: [{ type: 'uint256' }] },
] as const;

type IndexedLog = {
  address: Address;
  transactionHash: Hash;
  blockNumber: bigint;
  logIndex: number;
};

function jsonArgs(value: unknown): object {
  return JSON.parse(JSON.stringify(value, (_key, item: unknown) =>
    typeof item === 'bigint' ? item.toString() : item
  )) as object;
}

function required<T>(value: T | undefined, name: string): T {
  if (value === undefined || value === null) {
    throw new Error(`Indexed log is missing ${name}.`);
  }
  return value;
}

function requiredLogFields(log: {
  address: Address;
  transactionHash?: Hash;
  blockNumber?: bigint;
  logIndex?: number;
}): IndexedLog {
  return {
    address: log.address,
    transactionHash: required(log.transactionHash, 'transaction hash'),
    blockNumber: required(log.blockNumber, 'block number'),
    logIndex: required(log.logIndex, 'log index'),
  };
}

async function upsertProject(log: Awaited<ReturnType<typeof publicClient.getLogs<typeof createdEvent>>>[number]) {
  const args = log.args;
  const projectIdValue = required(args.projectId, 'project ID');
  const creator = required(args.creator, 'project creator');
  const token = required(args.token, 'token address');
  const bondingCurve = required(args.bondingCurve, 'bonding curve address');
  const treasury = required(args.treasury, 'treasury address');
  const liquidityReceiver = required(args.liquidityReceiver, 'liquidity receiver');
  const liquidityManager = required(args.liquidityManager, 'liquidity manager');
  const initialTokenSupply = required(args.initialTokenSupply, 'initial token supply');
  const initialPaymentLiquidity = required(args.initialPaymentLiquidity, 'initial payment liquidity');
  const graduationTarget = required(args.graduationTarget, 'graduation target');
  const imageURI = required(args.imageURI, 'image URI');
  const indexedLog = requiredLogFields(log);
  const projectId = String(projectIdValue);
  const tokenAddress = token.toLowerCase();
  const [tokenName, tokenSymbol, buyTaxBps, sellTaxBps, creatorShareBps, treasuryShareBps, liquidityShareBps, burnShareBps] =
    await Promise.all([
      publicClient.readContract({ address: token, abi: tokenMetadataAbi, functionName: 'name' }),
      publicClient.readContract({ address: token, abi: tokenMetadataAbi, functionName: 'symbol' }),
      publicClient.readContract({ address: token, abi: tokenMetadataAbi, functionName: 'buyTaxBps' }),
      publicClient.readContract({ address: token, abi: tokenMetadataAbi, functionName: 'sellTaxBps' }),
      publicClient.readContract({ address: token, abi: tokenMetadataAbi, functionName: 'creatorShareBps' }),
      publicClient.readContract({ address: token, abi: tokenMetadataAbi, functionName: 'treasuryShareBps' }),
      publicClient.readContract({ address: token, abi: tokenMetadataAbi, functionName: 'liquidityShareBps' }),
      publicClient.readContract({ address: token, abi: tokenMetadataAbi, functionName: 'burnShareBps' }),
    ]);

  const data = {
    creator: creator.toLowerCase(),
    tokenAddress,
    bondingCurveAddress: bondingCurve.toLowerCase(),
    treasuryAddress: treasury.toLowerCase(),
    liquidityReceiver: liquidityReceiver.toLowerCase(),
    liquidityManager: liquidityManager.toLowerCase(),
    tokenName,
    tokenSymbol,
    imageURI,
    initialTokenSupply: String(initialTokenSupply),
    initialPaymentLiquidity: String(initialPaymentLiquidity),
    graduationTarget: String(graduationTarget),
    curveFeeBps: 100,
    buyTaxBps: Number(buyTaxBps),
    sellTaxBps: Number(sellTaxBps),
    creatorShareBps: Number(creatorShareBps),
    treasuryShareBps: Number(treasuryShareBps),
    liquidityShareBps: Number(liquidityShareBps),
    burnShareBps: Number(burnShareBps),
    createdBlock: indexedLog.blockNumber,
    createdTransactionHash: indexedLog.transactionHash,
  };

  await prisma.project.upsert({
    where: { chainId_projectId: { chainId: config.CHAIN_ID, projectId } },
    create: { chainId: config.CHAIN_ID, projectId, ...data },
    update: data,
  });
}

async function persistEvent(log: IndexedLog, eventName: string, projectId: string | undefined, args: unknown) {
  const indexedLog = requiredLogFields(log);
  await prisma.chainEvent.upsert({
    where: {
      chainId_transactionHash_logIndex: {
        chainId: config.CHAIN_ID,
        transactionHash: indexedLog.transactionHash,
        logIndex: indexedLog.logIndex,
      },
    },
    create: {
      chainId: config.CHAIN_ID,
      contractAddress: indexedLog.address.toLowerCase(),
      eventName,
      transactionHash: indexedLog.transactionHash,
      blockNumber: indexedLog.blockNumber,
      logIndex: indexedLog.logIndex,
      projectId,
      args: jsonArgs(args),
    },
    update: { eventName, projectId, args: jsonArgs(args) },
  });
}

async function persistTrade(input: {
  log: IndexedLog;
  projectId: string;
  tokenAddress: string;
  curveAddress: string;
  trader: Address;
  side: 'buy' | 'sell';
  paymentAmount: bigint;
  tokenAmount: bigint;
}) {
  const { projectId, tokenAddress, curveAddress, trader, side, paymentAmount, tokenAmount } = input;
  const indexedLog = requiredLogFields(input.log);
  await prisma.trade.upsert({
    where: {
      chainId_transactionHash_logIndex: {
        chainId: config.CHAIN_ID,
        transactionHash: indexedLog.transactionHash,
        logIndex: indexedLog.logIndex,
      },
    },
    create: {
      chainId: config.CHAIN_ID,
      projectId,
      tokenAddress,
      curveAddress,
      trader: trader.toLowerCase(),
      side,
      paymentAmount: String(paymentAmount),
      tokenAmount: String(tokenAmount),
      transactionHash: indexedLog.transactionHash,
      blockNumber: indexedLog.blockNumber,
      logIndex: indexedLog.logIndex,
    },
    update: {},
  });
}

async function syncRange(fromBlock: bigint, toBlock: bigint) {
  const created = await publicClient.getLogs({ address: factory, event: createdEvent, fromBlock, toBlock, strict: true });
  for (const log of created) {
    await upsertProject(log);
    await persistEvent(log, 'ProjectCreated', String(required(log.args.projectId, 'project ID')), log.args);
  }

  const initialized = await publicClient.getLogs({ address: factory, event: initializedEvent, fromBlock, toBlock, strict: true });
  for (const log of initialized) {
    const projectId = String(required(log.args.projectId, 'project ID'));
    await prisma.project.updateMany({
      where: { chainId: config.CHAIN_ID, projectId },
      data: { initialized: true, initializedBlock: log.blockNumber },
    });
    await persistEvent(log, 'ProjectInitialized', projectId, log.args);
  }

  const projects = await prisma.project.findMany({
    where: { chainId: config.CHAIN_ID },
    select: { projectId: true, tokenAddress: true, bondingCurveAddress: true },
  });
  for (const project of projects) {
    const curveAddress = getAddress(project.bondingCurveAddress);
    const bought = await publicClient.getLogs({ address: curveAddress, event: boughtEvent, fromBlock, toBlock, strict: true });
    for (const log of bought) {
      await persistTrade({
        log,
        projectId: project.projectId,
        tokenAddress: project.tokenAddress,
        curveAddress,
        trader: required(log.args.buyer, 'buyer'),
        side: 'buy',
        paymentAmount: required(log.args.paymentAmount, 'buy payment amount'),
        tokenAmount: required(log.args.tokenAmountReceived, 'bought token amount'),
      });
      await persistEvent(log, 'Bought', project.projectId, log.args);
    }

    const sold = await publicClient.getLogs({ address: curveAddress, event: soldEvent, fromBlock, toBlock, strict: true });
    for (const log of sold) {
      await persistTrade({
        log,
        projectId: project.projectId,
        tokenAddress: project.tokenAddress,
        curveAddress,
        trader: required(log.args.seller, 'seller'),
        side: 'sell',
        paymentAmount: required(log.args.paymentAmount, 'sell payment amount'),
        tokenAmount: required(log.args.grossTokenAmount, 'sold token amount'),
      });
      await persistEvent(log, 'Sold', project.projectId, log.args);
    }

    const graduated = await publicClient.getLogs({ address: curveAddress, event: graduatedEvent, fromBlock, toBlock, strict: true });
    for (const log of graduated) {
      await prisma.project.updateMany({
        where: { chainId: config.CHAIN_ID, projectId: project.projectId },
        data: { graduated: true, graduatedBlock: log.blockNumber },
      });
      await persistEvent(log, 'Graduated', project.projectId, log.args);
    }
  }

  await prisma.indexerState.upsert({
    where: { chainId_indexerName: { chainId: config.CHAIN_ID, indexerName: 'pegasus' } },
    create: { chainId: config.CHAIN_ID, indexerName: 'pegasus', lastBlock: toBlock },
    update: { lastBlock: toBlock },
  });
}

export async function runOnce() {
  const [actualChainId, head] = await Promise.all([
    publicClient.getChainId(),
    publicClient.getBlockNumber(),
  ]);
  if (actualChainId !== config.CHAIN_ID) {
    throw new Error(`RPC chain ID ${actualChainId} does not match configured CHAIN_ID ${config.CHAIN_ID}.`);
  }

  const safeHead = head > config.INDEXER_CONFIRMATIONS ? head - config.INDEXER_CONFIRMATIONS : 0n;
  const state = await prisma.indexerState.findUnique({
    where: { chainId_indexerName: { chainId: config.CHAIN_ID, indexerName: 'pegasus' } },
  });
  const from = state ? state.lastBlock + 1n : config.INDEXER_START_BLOCK;
  if (from > safeHead) return { from, to: safeHead, processed: false };

  const batchSize = 500n;
  const to = from + batchSize - 1n < safeHead ? from + batchSize - 1n : safeHead;
  await syncRange(from, to);
  return { from, to, processed: true };
}

export async function runIndexer(isStopping: () => boolean) {
  while (!isStopping()) {
    try {
      console.log('[indexer]', await runOnce());
    } catch (error) {
      console.error('[indexer] failed to process block range', error);
    }

    if (!isStopping()) {
      await new Promise(resolve => setTimeout(resolve, config.INDEXER_POLL_INTERVAL_MS));
    }
  }
}
