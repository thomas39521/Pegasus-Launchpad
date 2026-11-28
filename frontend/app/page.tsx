'use client';

import Link from 'next/link';
import { useMemo, useState } from 'react';
import Shell from '../components/Shell';

const tokens = [
 {name:'Pegasus',symbol:'PEG',price:'$0.002481',change:'+24.8%',progress:74,raised:'$74.2K',target:'$100K',market:'$2.48M',volume:'$842K',holders:'4,821',image:'/assets/token-art/pegasus.png',badge:'Live',tone:'green'},
 {name:'Shiba Dream',symbol:'SHIBD',price:'$0.001842',change:'+32.1%',progress:68,raised:'$68.4K',target:'$100K',market:'$1.84M',volume:'$721K',holders:'3,920',image:'/assets/token-art/shiba.png',badge:'Trending',tone:'orange'},
 {name:'DragonRise',symbol:'DRGN',price:'$0.012763',change:'+18.9%',progress:56,raised:'$56.3K',target:'$100K',market:'$3.12M',volume:'$632K',holders:'5,120',image:'/assets/token-art/dragon.png',badge:'New',tone:'gold'},
 {name:'Pengu',symbol:'PENGU',price:'$0.004271',change:'+12.3%',progress:82,raised:'$82.1K',target:'$100K',market:'$1.27M',volume:'$421K',holders:'2,771',image:'/assets/token-art/pengu.png',badge:'Trending',tone:'orange'}
];

function TokenCard({t}:{t:any}) { return <article className="token-card">
  <div className="token-art">
    <img className="token-art-image" src={t.image} alt={`${t.name} token artwork`} />
    <div className="token-art-vignette" />
    <span className={`badge ${t.tone}`}>{t.tone==='green'?'✦':t.tone==='orange'?'🔥':'✦'} {t.badge}</span>
    <div className="art-label"><span>{t.symbol}</span><small>{t.name} Token</small></div>
  </div>
  <div className="token-body">
    <div className="token-title"><div><h3>{t.name}</h3><p>{t.name} Token · <b>{t.symbol}</b></p></div><strong>{t.change}</strong></div>
    <div className="price">{t.price}</div>
    <div className="progress-head"><span>Graduation</span><b>{t.progress}%</b></div>
    <div className="progress"><span style={{width:`${t.progress}%`}}/></div>
    <div className="raised"><span>{t.raised} / {t.target}</span><b>{t.progress}%</b></div>
    <div className="metrics"><div><b>{t.market}</b><span>Market Cap</span></div><div><b>{t.volume}</b><span>Volume</span></div><div><b>{t.holders}</b><span>Holders</span></div></div>
    <Link className="view" href={`/token/${t.symbol.toLowerCase()}`}>View Token <span>→</span></Link>
  </div>
</article> }

export default function Home() {
 const [query,setQuery]=useState('');
 const filtered=useMemo(()=>tokens.filter(t=>(t.name+t.symbol).toLowerCase().includes(query.toLowerCase())),[query]);
 return <Shell><main id="home">
   <section className="hero">
     <div className="hero-bg"/><div className="hero-overlay"/>
     <div className="hero-copy">
       <div className="eyebrow">✦ THE NEXT-GEN DEFI LAUNCHPAD</div>
       <h1>Launch the Next<br/><span>Great Token</span></h1>
       <p>Discover · Create · Trade · Graduate</p>
       <div className="hero-actions"><Link className="primary" href="/explore">🚀 Explore Launches <span>→</span></Link><Link className="secondary" href="/create">＋ Create Token</Link></div>
       <div className="stats"><div><b>12,482</b><span>Total Launches</span></div><div><b>248.7K</b><span>Total Users</span></div><div><b>$892M</b><span>Total Volume</span></div><div><b>3,892</b><span>Graduated Tokens</span></div><div><b>1,203</b><span>Active Projects</span></div></div>
     </div>
   </section>

   <section className="trending" id="trending">
     <div className="section-head"><div><span className="section-kicker">🔥 DISCOVER WHAT'S MOVING</span><h2>Trending Tokens</h2></div><div className="tools"><label>⌕<input placeholder="Search tokens" value={query} onChange={e=>setQuery(e.target.value)}/></label><Link href="/explore">View All →</Link></div></div>
     <div className="grid">{filtered.map(t=><TokenCard t={t} key={t.symbol}/>)}</div>
   </section>

   <section className="feature-grid">
     {[['♛','Fair Launch','Transparent token economics and visible graduation rules.'],['◈','Secure by Design','Role-based permissions and post-graduation policy controls.'],['⚡','Graduation','Bonding curves graduate into managed liquidity flows.'],['◎','Community Driven','Discover projects, track activity and build together.']].map(([icon,title,desc])=><article key={title}><span className="feature-icon">{icon}</span><div><h3>{title}</h3><p>{desc}</p></div></article>)}
   </section>

   <section className="feature"><div><span className="section-kicker">🪽 BUILT FOR THE NEXT WAVE</span><h2>From idea to<br/><span>liquid market.</span></h2><p>Launch with programmable token economics, bonding curves, presales, vesting and graduation — wrapped in a premium experience.</p><div className="hero-actions"><Link className="primary" href="/create">Create your token →</Link><Link className="secondary" href="/docs">Read the docs</Link></div></div><div className="feature-orb"><img src="/assets/pegasus-logo.png" alt="Pegasus"/></div></section>

   <footer><div className="brand"><img src="/assets/pegasus-logo.png" alt="Pegasus"/><span><b>PEGASUS</b><small>LAUNCHPAD</small></span></div><p>Discover · Create · Trade · Graduate</p><span>© 2026 Pegasus Launchpad</span></footer>
 </main></Shell>
}
