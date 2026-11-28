'use client';

import Shell from '../../components/Shell';
import TokenCard from '../../components/TokenCard';
import { tokens, type LaunchToken } from '../../lib/tokens';
import { normalizeProject } from '../../lib/project';
import { useEffect, useState } from 'react';

const API_URL = process.env.NEXT_PUBLIC_API_URL || 'http://localhost:4000/api/v1';

export default function Explore(){
  const [items,setItems]=useState<LaunchToken[]>(tokens);
  const [loading,setLoading]=useState(true);
  useEffect(()=>{fetch(`${API_URL}/projects?limit=24`).then(r=>r.ok?r.json():Promise.reject()).then(d=>setItems(d.items.map(normalizeProject))).catch(()=>{}).finally(()=>setLoading(false));},[]);
  return <Shell><main className="subpage"><div className="subhero compact"><span className="section-kicker">DISCOVER THE LAUNCHPAD</span><h1>Explore <span>tokens.</span></h1><p>Every project is indexed from the Pegasus smart contracts. Token artwork comes from the token's on-chain image URI.</p><div className="bigsearch">⌕ <input placeholder="Search by name, symbol or address" /></div></div><div className="chiprow"><button className="chip active">All</button><button className="chip">Trending</button><button className="chip">New</button><button className="chip">Graduating</button><button className="chip">Graduated</button></div>{loading&&<p className="loading-note">Loading indexed launches…</p>}<div className="grid">{items.map(t=><TokenCard key={`${t.symbol}-${t.address??t.image}`} token={t}/>)}</div></main></Shell>;
}
