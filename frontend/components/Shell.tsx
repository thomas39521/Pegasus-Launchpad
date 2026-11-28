'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useState } from 'react';
import { useAccount, useConnect, useDisconnect } from 'wagmi';

const nav = [
  ['Home', '/'], ['Explore', '/explore'], ['Create', '/create'],
  ['Portfolio', '/portfolio'], ['Leaderboard', '/leaderboard'], ['Docs', '/docs']
];
const icons: Record<string,string> = { Home:'⌂', Explore:'⌕', Create:'✦', Portfolio:'▣', Leaderboard:'♜', Docs:'▤' };

export default function Shell({children}:{children:React.ReactNode}) {
  const pathname = usePathname();
  const [walletOpen, setWalletOpen] = useState(false);
  const [menuOpen, setMenuOpen] = useState(false);
  const {address,isConnected} = useAccount();
  const {connect,connectors,isPending} = useConnect();
  const {disconnect} = useDisconnect();
  const active = nav.find(([n,h]) => pathname === h || (h !== '/' && pathname.startsWith(h)))?.[0] ?? '';

  function connectWallet() {
    const connector = connectors.find(c => c.id === 'injected') ?? connectors[0];
    if (connector) connect({connector});
  }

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
        <button className="icon-button" aria-label="Theme">☼</button>
        {isConnected && address ? (
          <button className="wallet" onClick={()=>disconnect()} title="Disconnect wallet">
            ◉ <span>{address.slice(0,6)}…{address.slice(-4)}</span><em>×</em>
          </button>
        ) : (
          <button className="wallet" onClick={()=>setWalletOpen(true)}>◉ <span>Connect Wallet</span><em>↗</em></button>
        )}
        <button className="menu-button" onClick={()=>setMenuOpen(v=>!v)} aria-expanded={menuOpen} aria-label="Open navigation">☰</button>
      </div>
    </header>
    {menuOpen && <div className="mobile-menu">{nav.map(([name,href])=><Link key={name} href={href} onClick={()=>setMenuOpen(false)}>{icons[name]} {name}</Link>)}{isConnected ? <button onClick={()=>disconnect()}>◉ Disconnect</button> : <button onClick={()=>setWalletOpen(true)}>◉ Connect Wallet</button>}</div>}
    {walletOpen && !isConnected && <div className="modal-backdrop" onMouseDown={()=>setWalletOpen(false)}><div className="wallet-modal" onMouseDown={e=>e.stopPropagation()}>
      <button className="modal-close" onClick={()=>setWalletOpen(false)}>×</button>
      <div className="wallet-mark">🪽</div><span className="section-kicker">WALLET CONNECTION</span>
      <h2>Enter the Pegasus world.</h2><p>Connect your browser wallet to sign token launches and trades.</p>
      {connectors.map(connector=><button className="wallet-choice" key={connector.uid} disabled={isPending} onClick={()=>{connect({connector});setWalletOpen(false)}}><span>◈</span><div><b>{connector.name}</b><small>Browser wallet</small></div><strong>→</strong></button>)}
      <div className="wallet-note">Network: <b>Ethereum Sepolia</b></div>
    </div></div>}
    {children}
  </>;
}
