import 'dotenv/config';
import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import rateLimit from 'express-rate-limit';
import { prisma } from './db';
import { config } from './config';
import { runOnce } from './indexer';

const app = express();
app.use(helmet());
app.use(cors({ origin: config.FRONTEND_URL.split(',').map(x=>x.trim()), credentials: false }));
app.use(express.json({limit:'256kb'}));
app.use(rateLimit({windowMs:60_000,max:180,standardHeaders:true,legacyHeaders:false}));

const publicProject = (p:any) => ({
  projectId:p.projectId, creator:p.creator, tokenAddress:p.tokenAddress, bondingCurveAddress:p.bondingCurveAddress,
  treasuryAddress:p.treasuryAddress, liquidityReceiver:p.liquidityReceiver, liquidityManager:p.liquidityManager,
  name:p.tokenName, symbol:p.tokenSymbol, image:p.imageURI, imageURI:p.imageURI,
  initialTokenSupply:p.initialTokenSupply, initialPaymentLiquidity:p.initialPaymentLiquidity,
  graduationTarget:p.graduationTarget, buyTaxBps:p.buyTaxBps, sellTaxBps:p.sellTaxBps,
  initialized:p.initialized, createdBlock:p.createdBlock?.toString(), createdTransactionHash:p.createdTransactionHash
});

app.get('/api/v1',(_,res)=>res.json({name:'Pegasus Launchpad API',version:'2.0.0',chainId:config.CHAIN_ID}));
app.get('/api/v1/health',async(_,res)=>{
  const state=await prisma.indexerState.findUnique({where:{chainId_indexerName:{chainId:config.CHAIN_ID,indexerName:'pegasus'}}});
  res.json({ok:true,chainId:config.CHAIN_ID,indexerBlock:state?.lastBlock?.toString()??null});
});
app.get('/api/v1/projects',async(req,res)=>{
  const page=Math.max(1,Number(req.query.page||1)); const limit=Math.min(100,Math.max(1,Number(req.query.limit||24)));
  const [items,total]=await Promise.all([
    prisma.project.findMany({where:{chainId:config.CHAIN_ID},orderBy:{createdAt:'desc'},skip:(page-1)*limit,take:limit}),
    prisma.project.count({where:{chainId:config.CHAIN_ID}})
  ]);
  res.json({page,limit,total,items:items.map(publicProject)});
});
app.get('/api/v1/projects/:id',async(req,res)=>{
  const p=await prisma.project.findFirst({where:{chainId:config.CHAIN_ID,OR:[{projectId:req.params.id},{tokenAddress:req.params.id.toLowerCase()},{tokenSymbol:{equals:req.params.id,mode:'insensitive'}}]}});
  if(!p) return res.status(404).json({error:'Project not found'});
  const trades=await prisma.trade.findMany({where:{chainId:config.CHAIN_ID,projectId:p.projectId},orderBy:{blockNumber:'desc'},take:50});
  res.json({...publicProject(p),trades});
});
app.get('/api/v1/activity',async(req,res)=>{
  const page=Math.max(1,Number(req.query.page||1)); const limit=Math.min(100,Math.max(1,Number(req.query.limit||50)));
  const [items,total]=await Promise.all([
    prisma.chainEvent.findMany({where:{chainId:config.CHAIN_ID},orderBy:{blockNumber:'desc'},skip:(page-1)*limit,take:limit}),
    prisma.chainEvent.count({where:{chainId:config.CHAIN_ID}})
  ]);
  res.json({page,limit,total,items:items.map(e=>({...e,blockNumber:e.blockNumber.toString()}))});
});
app.get('/api/v1/wallet/:address/projects',async(req,res)=>{
  const address=req.params.address.toLowerCase();
  const projects=await prisma.project.findMany({where:{chainId:config.CHAIN_ID,creator:address},orderBy:{createdAt:'desc'}});
  res.json({items:projects.map(publicProject)});
});
app.get('/api/v1/wallet/:address/events',async(req,res)=>{
  const address=req.params.address.toLowerCase();
  const items=await prisma.chainEvent.findMany({where:{chainId:config.CHAIN_ID,transactionFrom:address},orderBy:{blockNumber:'desc'},take:100});
  res.json({items});
});

app.listen(config.PORT,()=>console.log(`Pegasus API listening on ${config.PORT}`));
void runOnce().catch(e=>console.error('[indexer initial sync]',e));
