'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useState } from 'react';
import {
  ArrowUpRight,
  BookOpenText,
  House,
  Menu,
  QrCode,
  Search,
  Sparkles,
  Sun,
  Trophy,
  Wallet,
  WalletCards,
  X,
} from 'lucide-react';

const nav = [
  { name: 'Home', href: '/', Icon: House },
  { name: 'Explore', href: '/explore', Icon: Search },
  { name: 'Create', href: '/create', Icon: Sparkles },
  { name: 'Portfolio', href: '/portfolio', Icon: WalletCards },
  { name: 'Leaderboard', href: '/leaderboard', Icon: Trophy },
  { name: 'Docs', href: '/docs', Icon: BookOpenText },
];

export default function Shell({children}:{children:React.ReactNode}) {
  const pathname = usePathname();
  const [walletOpen, setWalletOpen] = useState(false);
  const [menuOpen, setMenuOpen] = useState(false);
  const active = nav.find(({href}) => pathname === href || (href !== '/' && pathname.startsWith(href)))?.name ?? '';

  return <>
    <header className="nav">
      <Link className="brand" href="/">
        <img src="/assets/pegasus-logo.png" alt="Pegasus Launchpad" />
        <span><b>PEGASUS</b><small>LAUNCHPAD</small></span>
      </Link>
      <nav className="desktop-nav nav-pill">
        {nav.map(({name,href,Icon}) => <Link key={name} className={active===name?'active':''} href={href}><Icon size={16} strokeWidth={2} aria-hidden="true"/>{name}</Link>)}
      </nav>
      <div className="nav-actions">
        <button className="icon-button" aria-label="Toggle theme"><Sun size={18} aria-hidden="true"/></button>
        <button className="wallet" onClick={()=>setWalletOpen(true)}><Wallet size={16} aria-hidden="true"/><span>Connect Wallet</span><ArrowUpRight size={15} aria-hidden="true"/></button>
        <button className="menu-button" onClick={()=>setMenuOpen(v=>!v)} aria-expanded={menuOpen} aria-label={menuOpen ? 'Close navigation' : 'Open navigation'}>{menuOpen ? <X size={20} aria-hidden="true"/> : <Menu size={20} aria-hidden="true"/>}</button>
      </div>
    </header>
    {menuOpen && <div className="mobile-menu">{nav.map(({name,href,Icon})=><Link key={name} href={href} onClick={()=>setMenuOpen(false)}><Icon size={17} aria-hidden="true"/>{name}</Link>)}<button onClick={()=>setWalletOpen(true)}><Wallet size={17} aria-hidden="true"/>Connect Wallet</button></div>}
    {walletOpen && <div className="modal-backdrop" onMouseDown={()=>setWalletOpen(false)}><div className="wallet-modal" onMouseDown={e=>e.stopPropagation()}>
      <button className="modal-close" onClick={()=>setWalletOpen(false)} aria-label="Close wallet dialog"><X size={20} aria-hidden="true"/></button>
      <div className="wallet-mark"><Sparkles size={32} aria-hidden="true"/></div><span className="section-kicker">WALLET CONNECTION</span>
      <h2>Enter the Pegasus world.</h2><p>Choose a wallet to continue. This UI is ready for Wagmi/WalletConnect integration.</p>
      <button className="wallet-choice"><Wallet size={25} aria-hidden="true"/><div><b>MetaMask</b><small>Browser wallet</small></div><ArrowUpRight size={17} aria-hidden="true"/></button>
      <button className="wallet-choice"><QrCode size={25} aria-hidden="true"/><div><b>WalletConnect</b><small>Scan with your wallet</small></div><ArrowUpRight size={17} aria-hidden="true"/></button>
      <div className="wallet-note">Network: <b>Ethereum Sepolia</b></div>
    </div></div>}
    {children}
  </>;
}
