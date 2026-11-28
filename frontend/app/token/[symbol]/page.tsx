'use client';

import Link from 'next/link';
import {useParams} from 'next/navigation';
import {useEffect,useState} from 'react';
import Shell from '../../../components/Shell';
import TokenArtwork from '../../../components/TokenArtwork';
import { getTokenBySymbol, type LaunchToken } from '../../../lib/tokens';
import { normalizeProject } from '../../../lib/project';
import { curveAbi, erc20Abi, FACTORY_ADDRESS, PAYMENT_TOKEN_ADDRESS } from '../../../lib/contracts';
import { useAccount,usePublicClient,useWriteContract } from 'wagmi';
import { parseUnits, formatUnits } from 'viem';

const API_URL = process.env.NEXT_PUBLIC_API_URL || 'http://localhost:4000/api/v1';

export default function TokenPage(){
  const {symbol}=useParams<{symbol:string}>();
  const fallback=getTokenBySymbol(String(symbol));
  const [t,setT]=useState<LaunchToken>(fallback);
  const [side,setSide]=useState<'buy'|'sell'>('buy');
  const [amount,setAmount]=useState('');
  const [quote,setQuote]=useState('—');
  const [status,setStatus]=useState('');
  const {address,isConnected}=useAccount();
  const publicClient=usePublicClient();
  const {writeContractAsync}=useWriteContract();

  useEffect(()=>{fetch(`${API_URL}/projects/${encodeURIComponent(String(symbol))}`).then(r=>r.ok?r.json():Promise.reject()).then(p=>setT(normalizeProject(p))).catch(()=>{});},[symbol]);

  useEffect(()=>{
    async function quoteTrade(){
      if(!publicClient || !t.curveAddress || !amount || Number(amount)<=0) {setQuote('—');return;}
      try {
        if(side==='buy') {
          const q=await publicClient.readContract({address:t.curveAddress as `0x${string}`,abi:curveAbi,functionName:'getAmountOutBuy',args:[parseUnits(amount,6)]});
          setQuote(`${Number(formatUnits(q as bigint,18)).toLocaleString(undefined,{maximumFractionDigits:4})} ${t.symbol}`);
        } else {
          const q=await publicClient.readContract({address:t.curveAddress as `0x${string}`,abi:curveAbi,functionName:'getAmountOutSell',args:[parseUnits(amount,18)]});
          setQuote(`${Number(formatUnits(q as bigint,6)).toLocaleString(undefined,{maximumFractionDigits:4})} USDC`);
        }
      } catch { setQuote('—'); }
    }
    void quoteTrade();
  },[publicClient,t.curveAddress,amount,side,t.symbol]);

  async function trade(){
    if(!isConnected||!address){setStatus('Connect your wallet first.');return;}
    if(!t.address||!t.curveAddress){setStatus('This token is not indexed on-chain yet.');return;}
    if(!amount||Number(amount)<=0){setStatus('Enter an amount.');return;}
    if(!publicClient){setStatus('Blockchain client unavailable.');return;}
    try {
      setStatus('Waiting for wallet…');
      if(side==='buy'){
        const units=parseUnits(amount,6);
        const approve=await writeContractAsync({address:PAYMENT_TOKEN_ADDRESS,abi:erc20Abi,functionName:'approve',args:[t.curveAddress as `0x${string}`,units]});
        await publicClient.waitForTransactionReceipt({hash:approve});
        const min=0n;
        const tx=await writeContractAsync({address:t.curveAddress as `0x${string}`,abi:curveAbi,functionName:'buy',args:[units,min]});
        await publicClient.waitForTransactionReceipt({hash:tx});
      } else {
        const units=parseUnits(amount,18);
        const approve=await writeContractAsync({address:t.address as `0x${string}`,abi:erc20Abi,functionName:'approve',args:[t.curveAddress as `0x${string}`,units]});
        await publicClient.waitForTransactionReceipt({hash:approve});
        const tx=await writeContractAsync({address:t.curveAddress as `0x${string}`,abi:curveAbi,functionName:'sell',args:[units,0n]});
        await publicClient.waitForTransactionReceipt({hash:tx});
      }
      setStatus('Transaction confirmed.');
    } catch(e){setStatus(e instanceof Error?e.message:'Transaction failed.');}
  }

  return <Shell><main className="tokenpage">
    <section className="tokenhero">
      <div className="tokenhero-art"><TokenArtwork src={t.image} alt={`${t.name} token artwork`}/></div>
      <div className="tokenhero-copy"><span className="badge green">✦ {t.badge.toUpperCase()}</span><h1>{t.name} <span>{t.symbol}</span></h1><p className="muted">A community-driven launch powered by Pegasus bonding-curve infrastructure.</p><div className="bigprice">{t.price} <b>{t.change}</b></div><div className="progress-head"><span>Graduation progress</span><b>{t.progress}%</b></div><div className="progress"><span style={{width:`${t.progress}%`}}/></div><div className="metrics big"><div><b>{t.market}</b><span>Market Cap</span></div><div><b>{t.volume}</b><span>24h Volume</span></div><div><b>{t.holders}</b><span>Holders</span></div></div>{t.address&&<code className="address-line">{t.address}</code>}<Link className="secondary" href="/explore">← Back to Explore</Link></div>
    </section>
    <section className="trade"><div className="tablecard"><div className="chart"><span>Bonding Curve</span><b>{t.initialized===undefined?'Indexed launch':'Live on-chain project'}</b><p>Price quotes below are read directly from the project's BondingCurve contract.</p></div></div><div className="tradebox"><div className="tabs"><button className={side==='buy'?'active':''} onClick={()=>setSide('buy')}>Buy</button><button className={side==='sell'?'active':''} onClick={()=>setSide('sell')}>Sell</button></div><label>{side==='buy'?`You pay (USDC)`:`You sell (${t.symbol})`}<input value={amount} onChange={e=>setAmount(e.target.value)} placeholder={side==='buy'?'100':'40000'}/></label><label>Estimated receive<input readOnly value={quote}/></label><div className="fees"><span>Minimum output</span><b>0 (set slippage in production)</b><span>Curve fee</span><b>Configured by contract</b></div><button className="primary full" onClick={trade}>{side==='buy'?`Buy ${t.symbol}`:`Sell ${t.symbol}`} →</button>{status&&<p className="trade-status">{status}</p>}</div></section>
  </main></Shell>;
}
