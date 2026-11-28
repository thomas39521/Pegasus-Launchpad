import 'dotenv/config';
import { createPublicClient, http, parseAbiItem, type Address, type Log } from 'viem';
import { sepolia } from 'viem/chains';
import { prisma } from './db';
import { config } from './config';

const publicClient = createPublicClient({ chain: sepolia, transport: http(config.RPC_URL) });
const factory = config.FACTORY_ADDRESS as Address;

const createdEvent = parseAbiItem('event ProjectCreated(uint256 indexed projectId,address indexed creator,address indexed token,address bondingCurve,address treasury,address liquidityReceiver,address liquidityManager,uint256 initialTokenSupply,uint256 initialPaymentLiquidity,uint256 graduationTarget,string imageURI)');
const initializedEvent = parseAbiItem('event ProjectInitialized(uint256 indexed projectId,address indexed creator,address indexed bondingCurve,uint256 tokenAmount,uint256 paymentAmount)');
const boughtEvent = parseAbiItem('event Bought(address indexed buyer,uint256 paymentAmount,uint256 grossTokenAmount,uint256 tokenTaxAmount,uint256 tokenAmountReceived,uint256 feeAmount)');
const soldEvent = parseAbiItem('event Sold(address indexed seller,uint256 grossTokenAmount,uint256 netTokenAmount,uint256 paymentAmount,uint256 feeAmount)');
const graduatedEvent = parseAbiItem('event Graduated(uint256 saleTokenReserve,uint256 paymentTokenReserve)');

function jsonArgs(value: unknown): any {
  return JSON.parse(JSON.stringify(value, (_, v) => typeof v === 'bigint' ? v.toString() : v));
}

async function upsertProject(log: any) {
  const a = log.args;
  const projectId = String(a.projectId);
  const tokenAddress = String(a.token).toLowerCase();
  let tokenName: string | null = null;
  let tokenSymbol: string | null = null;
  try {
    tokenName = await publicClient.readContract({address: tokenAddress as Address, abi:[{type:'function',name:'name',stateMutability:'view',inputs:[],outputs:[{type:'string'}]}]});
    tokenSymbol = await publicClient.readContract({address: tokenAddress as Address, abi:[{type:'function',name:'symbol',stateMutability:'view',inputs:[],outputs:[{type:'string'}]}]});
  } catch {}
  await prisma.project.upsert({
    where: { chainId_projectId: { chainId: config.CHAIN_ID, projectId } },
    create: {
      chainId: config.CHAIN_ID, projectId, creator: String(a.creator).toLowerCase(), tokenAddress,
      bondingCurveAddress: String(a.bondingCurve).toLowerCase(), treasuryAddress: String(a.treasury).toLowerCase(),
      liquidityReceiver: String(a.liquidityReceiver).toLowerCase(), liquidityManager: String(a.liquidityManager).toLowerCase(),
      imageURI: a.imageURI ?? '', tokenName, tokenSymbol, initialTokenSupply: String(a.initialTokenSupply),
      initialPaymentLiquidity: String(a.initialPaymentLiquidity), graduationTarget: String(a.graduationTarget),
      curveFeeBps: 100, buyTaxBps: 0, sellTaxBps: 0, createdBlock: log.blockNumber,
      createdTransactionHash: log.transactionHash,
    },
    update: {
      creator: String(a.creator).toLowerCase(), tokenAddress, bondingCurveAddress: String(a.bondingCurve).toLowerCase(),
      treasuryAddress: String(a.treasury).toLowerCase(), liquidityReceiver: String(a.liquidityReceiver).toLowerCase(),
      liquidityManager: String(a.liquidityManager).toLowerCase(), imageURI: a.imageURI ?? '', tokenName, tokenSymbol,
      initialTokenSupply: String(a.initialTokenSupply), initialPaymentLiquidity: String(a.initialPaymentLiquidity),
      graduationTarget: String(a.graduationTarget), createdBlock: log.blockNumber, createdTransactionHash: log.transactionHash,
    }
  });
}

async function persistEvent(log: any, eventName: string, projectId?: string, args?: unknown) {
  await prisma.chainEvent.upsert({
    where: { chainId_transactionHash_logIndex: { chainId: config.CHAIN_ID, transactionHash: log.transactionHash, logIndex: Number(log.logIndex) } },
    create: {
      chainId: config.CHAIN_ID, contractAddress: String(log.address).toLowerCase(), eventName,
      transactionHash: log.transactionHash, blockNumber: log.blockNumber, logIndex: Number(log.logIndex),
      transactionFrom: log.transactionHash ? undefined : undefined, projectId, args: jsonArgs(args ?? log.args ?? {})
    },
    update: { eventName, projectId, args: jsonArgs(args ?? log.args ?? {}) }
  });
}

async function syncRange(fromBlock: bigint, toBlock: bigint) {
  const created = await publicClient.getLogs({ address: factory, event: createdEvent, fromBlock, toBlock });
  for (const log of created) {
    await upsertProject(log);
    await persistEvent(log, 'ProjectCreated', String(log.args.projectId), log.args);
  }

  const initialized = await publicClient.getLogs({ address: factory, event: initializedEvent, fromBlock, toBlock });
  for (const log of initialized) {
    const projectId = String(log.args.projectId);
    await prisma.project.updateMany({ where:{chainId:config.CHAIN_ID,projectId}, data:{initialized:true,initializedBlock:log.blockNumber} });
    await persistEvent(log,'ProjectInitialized',projectId,log.args);
  }

  const projects = await prisma.project.findMany({ where:{chainId:config.CHAIN_ID}, select:{projectId:true,bondingCurveAddress:true} });
  for (const p of projects) {
    const curve = p.bondingCurveAddress as Address;
    const bought = await publicClient.getLogs({address:curve,event:boughtEvent,fromBlock,toBlock});
    for (const log of bought) {
      await prisma.trade.upsert({
        where:{chainId_transactionHash_logIndex:{chainId:config.CHAIN_ID,transactionHash:log.transactionHash,logIndex:Number(log.logIndex)}},
        create:{chainId:config.CHAIN_ID,projectId:p.projectId,tokenAddress:(await prisma.project.findUnique({where:{chainId_projectId:{chainId:config.CHAIN_ID,projectId:p.projectId}}}))!.tokenAddress,curveAddress:curve.toLowerCase(),trader:String(log.args.buyer).toLowerCase(),side:'buy',paymentAmount:String(log.args.paymentAmount),tokenAmount:String(log.args.tokenAmountReceived),transactionHash:log.transactionHash,blockNumber:log.blockNumber,logIndex:Number(log.logIndex)},
        update:{}
      });
      await persistEvent(log,'Bought',p.projectId,log.args);
    }
    const sold = await publicClient.getLogs({address:curve,event:soldEvent,fromBlock,toBlock});
    for (const log of sold) {
      const project = await prisma.project.findUnique({where:{chainId_projectId:{chainId:config.CHAIN_ID,projectId:p.projectId}}});
      if (!project) continue;
      await prisma.trade.upsert({
        where:{chainId_transactionHash_logIndex:{chainId:config.CHAIN_ID,transactionHash:log.transactionHash,logIndex:Number(log.logIndex)}},
        create:{chainId:config.CHAIN_ID,projectId:p.projectId,tokenAddress:project.tokenAddress,curveAddress:curve.toLowerCase(),trader:String(log.args.seller).toLowerCase(),side:'sell',paymentAmount:String(log.args.paymentAmount),tokenAmount:String(log.args.grossTokenAmount),transactionHash:log.transactionHash,blockNumber:log.blockNumber,logIndex:Number(log.logIndex)},
        update:{}
      });
      await persistEvent(log,'Sold',p.projectId,log.args);
    }
    const graduated = await publicClient.getLogs({address:curve,event:graduatedEvent,fromBlock,toBlock});
    for (const log of graduated) await persistEvent(log,'Graduated',p.projectId,log.args);
  }

  await prisma.indexerState.upsert({
    where:{chainId_indexerName:{chainId:config.CHAIN_ID,indexerName:'pegasus'}},
    create:{chainId:config.CHAIN_ID,indexerName:'pegasus',lastBlock:toBlock},
    update:{lastBlock:toBlock}
  });
}

export async function runOnce() {
  const head = await publicClient.getBlockNumber();
  const safeHead = head > config.INDEXER_CONFIRMATIONS ? head - config.INDEXER_CONFIRMATIONS : 0n;
  const state = await prisma.indexerState.findUnique({where:{chainId_indexerName:{chainId:config.CHAIN_ID,indexerName:'pegasus'}}});
  let from = state ? state.lastBlock + 1n : config.INDEXER_START_BLOCK;
  if (from > safeHead) return {from, to:safeHead, processed:false};
  const batch = 500n;
  const to = from + batch - 1n < safeHead ? from + batch - 1n : safeHead;
  await syncRange(from,to);
  return {from,to,processed:true};
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const loop = async () => {
    try { const r=await runOnce(); console.log('[indexer]',r); }
    catch (e) { console.error('[indexer]',e); }
  };
  void loop();
  setInterval(() => void loop(), config.INDEXER_POLL_INTERVAL_MS);
}
