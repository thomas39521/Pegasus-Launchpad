'use client';
import Shell from '../../components/Shell';
import TokenArtwork from '../../components/TokenArtwork';
import { useAccount,usePublicClient } from 'wagmi';
import { useEffect,useState } from 'react';
import { erc20Abi } from '../../lib/contracts';
import { normalizeProject } from '../../lib/project';
import type { LaunchToken } from '../../lib/tokens';

const API_URL=process.env.NEXT_PUBLIC_API_URL||'http://localhost:4000/api/v1';

export default function Portfolio(){
  const {address,isConnected}=useAccount(); const publicClient=usePublicClient();
  const [items,setItems]=useState<Array<LaunchToken & {balance:string}>>([]);
  useEffect(()=>{if(!address||!publicClient)return; fetch(`${API_URL}/projects?limit=100`).then(r=>r.json()).then(async d=>{
    const mapped=await Promise.all((d.items||[]).map(async (p:any)=>{
      const t=normalizeProject(p); if(!t.address)return null;
      try {const bal=await publicClient.readContract({address:t.address as `0x${string}`,abi:erc20Abi,functionName:'balanceOf',args:[address]}); return {...t,balance:bal.toString()};}catch{return null;}
    })); setItems(mapped.filter(Boolean) as any);
  }).catch(()=>setItems([]));},[address,publicClient]);

  return <Shell><main className="subpage"><div className="subhero compact"><span className="section-kicker">YOUR ON-CHAIN POSITION</span><h1>My <span>Portfolio</span></h1><p>Balances below are read from the connected wallet and the indexed Pegasus projects.</p></div>
    {!isConnected?<div className="notice">Connect your wallet to read your token balances.</div>:<section className="tablecard"><h2>Holdings</h2>{items.length===0?<p className="muted">No indexed token balances found.</p>:items.map(token=><div className="holding" key={token.address}><TokenArtwork src={token.image} alt={`${token.name} token artwork`} className="token-artwork--avatar"/><div><b>{token.symbol} · {token.name}</b><span>{token.balance} raw units</span></div><strong>On-chain</strong></div>)}</section>}
  </main></Shell>
}
