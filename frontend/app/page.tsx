'use client';

import Link from 'next/link';
import {
  ArrowRight,
  Blocks,
  BookOpenText,
  ChartCandlestick,
  ChartNoAxesColumnIncreasing,
  Flame,
  Image,
  Plus,
  Rocket,
  Scale,
  ShieldCheck,
  Sparkles,
  UsersRound,
} from 'lucide-react';
import Shell from '../components/Shell';
import TokenCard from '../components/TokenCard';
import { tokens } from '../lib/tokens';

const features = [
  { Icon: Scale, title: 'Fair Launch', description: 'Transparent token economics and visible graduation rules.' },
  { Icon: ShieldCheck, title: 'Secure by Design', description: 'Role-based permissions and post-graduation policy controls.' },
  { Icon: Rocket, title: 'Graduation', description: 'Bonding curves graduate into managed liquidity flows.' },
  { Icon: UsersRound, title: 'Community Driven', description: 'Discover projects, track activity and build together.' },
];

export default function Home() {
 return <Shell><main id="home">
   <section className="hero">
     <div className="hero-bg"/><div className="hero-overlay"/>
     <div className="hero-copy">
       <div className="eyebrow"><Sparkles size={14} aria-hidden="true"/> THE NEXT-GEN DEFI LAUNCHPAD</div>
       <h1>Launch the Next<br/><span>Great Token</span></h1>
       <p>Discover · Create · Trade · Graduate</p>
     </div>
     <div className="hero-actions"><Link className="primary" href="/explore"><Rocket size={16} aria-hidden="true"/> Explore Launches <ArrowRight size={16} aria-hidden="true"/></Link><Link className="secondary" href="/create"><Plus size={16} aria-hidden="true"/> Create Token</Link></div>
     <div className="stats">
       <div><ChartNoAxesColumnIncreasing className="stat-icon" aria-hidden="true"/><p><small>Total Launches</small><b>On-chain</b></p></div>
       <div><Blocks className="stat-icon" aria-hidden="true"/><p><small>Indexed Projects</small><b>Live</b></p></div>
       <div><ChartCandlestick className="stat-icon" aria-hidden="true"/><p><small>Trading</small><b>Bonding Curves</b></p></div>
       <div><Rocket className="stat-icon" aria-hidden="true"/><p><small>Graduation</small><b>Automated</b></p></div>
       <div><Image className="stat-icon" aria-hidden="true"/><p><small>Artwork</small><b>On-chain URI</b></p></div>
     </div>
   </section>

   <section className="trending" id="trending">
     <div className="section-head"><div><h2><Flame size={23} aria-hidden="true"/> Trending Tokens</h2></div><div className="tools"><Link href="/explore">View All <ArrowRight size={15} aria-hidden="true"/></Link></div></div>
     <div className="grid">{tokens.map(token=><TokenCard token={token} key={token.symbol}/>)}</div>
   </section>

   <section className="feature-grid">
     {features.map(({Icon,title,description})=><article key={title}><span className="feature-icon"><Icon size={22} strokeWidth={1.8} aria-hidden="true"/></span><div><h3>{title}</h3><p>{description}</p></div></article>)}
   </section>

   <section className="feature"><div><span className="section-kicker"><Sparkles size={14} aria-hidden="true"/> BUILT FOR THE NEXT WAVE</span><h2>From idea to<br/><span>liquid market.</span></h2><p>Launch with programmable token economics, bonding curves, presales, vesting and graduation — wrapped in a premium experience.</p><div className="hero-actions"><Link className="primary" href="/create">Create your token <ArrowRight size={16} aria-hidden="true"/></Link><Link className="secondary" href="/docs"><BookOpenText size={16} aria-hidden="true"/> Read the docs</Link></div></div><div className="feature-orb"><img src="/assets/pegasus-logo.png" alt="Pegasus"/></div></section>

   <footer><div className="brand"><img src="/assets/pegasus-logo.png" alt="Pegasus"/><span><b>PEGASUS</b><small>LAUNCHPAD</small></span></div><p>Discover · Create · Trade · Graduate</p><span>© 2026 Pegasus Launchpad</span></footer>
 </main></Shell>
}
