'use client';
import Link from 'next/link';
import Shell from '../../components/Shell';
import TokenArtwork from '../../components/TokenArtwork';
import { useEffect,useState } from 'react';
import { normalizeProject } from '../../lib/project';
import type { LaunchToken } from '../../lib/tokens';

const API_URL=process.env.NEXT_PUBLIC_API_URL||'http://localhost:4000/api/v1';
export default function Leaderboard(){
 const [items,setItems]=useState<LaunchToken[]>([]);
 useEffect(()=>{fetch(`${API_URL}/projects?limit=50`).then(r=>r.json()).then(d=>setItems((d.items||[]).map(normalizeProject))).catch(()=>{});},[]);
 return <Shell><main className="subpage"><div className="subhero compact"><span className="section-kicker">THE MARKET PULSE</span><h1>Top <span>Launches</span></h1><p>Rank projects from the same indexed launch registry used by Explore.</p></div><section className="leaderboard">{items.length?items.map((token,index)=><div className="rank" key={token.address}><b>#{index+1}</b><TokenArtwork src={token.image} alt={`${token.name} token artwork`} className="token-artwork--avatar"/><div><strong>{token.name}</strong><span>{token.initialized?'Active launch':'Created'}</span></div><em>{token.symbol}</em><strong className="gain">{token.change}</strong><Link className="view" href={`/token/${token.symbol.toLowerCase()}`}>View →</Link></div>):<p className="muted">Waiting for indexed projects…</p>}</section></main></Shell>
}
