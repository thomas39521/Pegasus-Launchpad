'use client';

import Link from 'next/link';
import Shell from '../components/Shell';
import TokenCard from '../components/TokenCard';
import { tokens, type LaunchToken } from '../lib/tokens';
import { normalizeProject } from '../lib/project';
import { useEffect, useState } from 'react';

const API_URL = process.env.NEXT_PUBLIC_API_URL || 'http://localhost:4000/api/v1';

export default function Home() {
 const [featured,setFeatured]=useState<LaunchToken[]>(tokens);
 useEffect(()=>{fetch(`${API_URL}/projects?limit=4`).then(r=>r.ok?r.json():Promise.reject()).then(d=>{if(d.items?.length)setFeatured(d.items.map(normalizeProject))}).catch(()=>{});},[]);
 return <Shell><main id="home">
   <section className="hero">
     <div className="hero-bg"/><div className="hero-overlay"/>
     <div className="hero-copy">
       <div className="eyebrow">✦ THE NEXT-GEN DEFI LAUNCHPAD</div>
       <h1>Launch the Next<br/><span>Great Token</span></h1>
       <p>Discover · Create · Trade · Graduate</p>
       <div className="hero-actions"><Link className="primary" href="/explore">🚀 Explore Launches <span>→</span></Link><Link className="secondary" href="/create">＋ Create Token</Link></div>
     </div>
     <div className="stats">
       <div><span className="stat-icon">▥</span><p><small>Total Launches</small><b>On-chain</b></p></div>
       <div><span className="stat-icon">👥</span><p><small>Indexed Projects</small><b>Live</b></p></div>
       <div><span className="stat-icon">◇</span><p><small>Trading</small><b>Bonding Curves</b></p></div>
       <div><span className="stat-icon">🚀</span><p><small>Graduation</small><b>Automated</b></p></div>
       <div><span className="stat-icon">★</span><p><small>Artwork</small><b>On-chain URI</b></p></div>
     </div>
   </section>
   <section className="trending" id="trending">
     <div className="section-head"><div><h2>🔥 Trending Tokens</h2></div><div className="tools"><Link href="/explore">View All →</Link></div></div>
     <div className="grid">{featured.map(token=><TokenCard token={token} key={`${token.symbol}-${token.address??token.image}`}/>)}</div>
   </section>
   <section className="feature-grid">
     {[['♛','Fair Launch','Transparent token economics and visible graduation rules.'],['◈','Secure by Design','Role-based permissions and post-graduation policy controls.'],['⚡','Graduation','Bonding curves graduate into managed liquidity flows.'],['◎','Community Driven','Discover projects, track activity and build together.']].map(([icon,title,desc])=><article key={title}><span className="feature-icon">{icon}</span><div><h3>{title}</h3><p>{desc}</p></div></article>)}
   </section>
   <section className="feature"><div><span className="section-kicker">🪽 BUILT FOR THE NEXT WAVE</span><h2>From idea to<br/><span>liquid market.</span></h2><p>Launch with programmable token economics, bonding curves, presales, vesting and graduation — wrapped in a premium experience.</p><div className="hero-actions"><Link className="primary" href="/create">Create your token →</Link><Link className="secondary" href="/docs">Read the docs</Link></div></div><div className="feature-orb"><img src="/assets/pegasus-logo.png" alt="Pegasus"/></div></section>
   <footer><div className="brand"><img src="/assets/pegasus-logo.png" alt="Pegasus"/><span><b>PEGASUS</b><small>LAUNCHPAD</small></span></div><p>Discover · Create · Trade · Graduate</p><span>© 2026 Pegasus Launchpad</span></footer>
 </main></Shell>
}
