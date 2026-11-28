'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useState } from 'react';

const nav = [
  ['Home', '/'], ['Explore', '/explore'], ['Create', '/create'],
  ['Portfolio', '/portfolio'], ['Leaderboard', '/leaderboard'], ['Docs', '/docs']
];
const icons: Record<string,string> = { Home:'⌂', Explore:'⌕', Create:'✦', Portfolio:'▣', Leaderboard:'♜', Docs:'▤' };

export default function Shell({children}:{children:React.ReactNode}) {
  const pathname = usePathname();
  const [walletOpen, setWalletOpen] = useState(false);
  const [menuOpen, setMenuOpen] = useState(false);
  const active = nav.find(([n,h]) => pathname === h || (h !== '/' && pathname.startsWith(h)))?.[0] ?? '';

  return <>
    <header className="nav">
      <Link className="brand" href="/">
        <img src="/assets/pegasus-logo.png" alt="Pegasus Launchpad" />
        <span><b>PEGASUS</b><small>LAUNCHPAD</small></span>
      </Link>
      <nav className="desktop-nav nav-pill">
        {nav.map(([name,href]) => <Link key={name} className={active===name?'active':''} href={href}><i>{icons[name]}</i>{name}</Link>)}
      </nav>
      <div className="nav-actions">
        <button className="icon-button" aria-label="Toggle theme">☼</button>
        <button className="wallet" onClick={()=>setWalletOpen(true)}>◉ <span>Connect Wallet</span><em>↗</em></button>
        <button className="menu-button" onClick={()=>setMenuOpen(v=>!v)} aria-expanded={menuOpen} aria-label="Open navigation">☰</button>
      </div>
    </header>
    {menuOpen && <div className="mobile-menu">{nav.map(([name,href])=><Link key={name} href={href} onClick={()=>setMenuOpen(false)}>{icons[name]} {name}</Link>)}<button onClick={()=>setWalletOpen(true)}>◉ Connect Wallet</button></div>}
    {walletOpen && <div className="modal-backdrop" onMouseDown={()=>setWalletOpen(false)}><div className="wallet-modal" onMouseDown={e=>e.stopPropagation()}>
      <button className="modal-close" onClick={()=>setWalletOpen(false)}>×</button>
      <div className="wallet-mark">🪽</div><span className="section-kicker">WALLET CONNECTION</span>
      <h2>Enter the Pegasus world.</h2><p>Choose a wallet to continue. This UI is ready for Wagmi/WalletConnect integration.</p>
      <button className="wallet-choice"><span>🦊</span><div><b>MetaMask</b><small>Browser wallet</small></div><strong>→</strong></button>
      <button className="wallet-choice"><span>◈</span><div><b>WalletConnect</b><small>Scan with your wallet</small></div><strong>→</strong></button>
      <div className="wallet-note">Network: <b>Ethereum Sepolia</b></div>
    </div></div>}
    {children}
  </>;
}
