'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useState } from 'react';
import { mainnet } from 'wagmi/chains';
import {
  ArrowUpRight,
  BookOpenText,
  House,
  Menu,
  Search,
  Sparkles,
  Sun,
  Trophy,
  Wallet,
  WalletCards,
  X,
} from 'lucide-react';
import { useAccount, useConnect, useDisconnect, useSwitchChain } from 'wagmi';
import { launchpadChain } from '../lib/contracts';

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
  const [walletError, setWalletError] = useState('');
  const { address, chainId, isConnected } = useAccount();
  const { connectAsync, connectors, isPending: isConnecting } = useConnect();
  const { disconnect } = useDisconnect();
  const { switchChainAsync, isPending: isSwitching } = useSwitchChain();
  const active = nav.find(({href}) => pathname === href || (href !== '/' && pathname.startsWith(href)))?.name ?? '';
  const wrongNetwork = isConnected && chainId !== launchpadChain.id;
  const walletLabel = address ? `${address.slice(0, 6)}…${address.slice(-4)}` : 'Connect Wallet';

  async function connectWallet() {
    const connector = connectors.find(item => item.id === 'injected') ?? connectors[0];
    if (!connector) {
      setWalletError('No browser wallet found. Install or enable an EVM wallet and try again.');
      return;
    }

    setWalletError('');
    try {
      await connectAsync({ connector, chainId: launchpadChain.id });
      setWalletOpen(false);
    } catch (error) {
      setWalletError(error instanceof Error ? error.message : 'Wallet connection failed.');
    }
  }

  async function switchToLaunchpadChain() {
    setWalletError('');
    try {
      await switchChainAsync({ chainId: launchpadChain.id });
    } catch (error) {
      setWalletError(error instanceof Error ? error.message : 'Could not switch wallet network.');
    }
  }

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
        <button className="wallet" onClick={()=>setWalletOpen(true)}><Wallet size={16} aria-hidden="true"/><span>{wrongNetwork ? 'Wrong network' : walletLabel}</span><ArrowUpRight size={15} aria-hidden="true"/></button>
        <button className="menu-button" onClick={()=>setMenuOpen(v=>!v)} aria-expanded={menuOpen} aria-label={menuOpen ? 'Close navigation' : 'Open navigation'}>{menuOpen ? <X size={20} aria-hidden="true"/> : <Menu size={20} aria-hidden="true"/>}</button>
      </div>
    </header>
    {menuOpen && <div className="mobile-menu">{nav.map(({name,href,Icon})=><Link key={name} href={href} onClick={()=>setMenuOpen(false)}><Icon size={17} aria-hidden="true"/>{name}</Link>)}<button onClick={()=>setWalletOpen(true)}><Wallet size={17} aria-hidden="true"/>Connect Wallet</button></div>}
    {walletOpen && <div className="modal-backdrop" onMouseDown={()=>setWalletOpen(false)}><div className="wallet-modal" onMouseDown={e=>e.stopPropagation()}>
      <button className="modal-close" onClick={()=>setWalletOpen(false)} aria-label="Close wallet dialog"><X size={20} aria-hidden="true"/></button>
      <div className="wallet-mark"><Sparkles size={32} aria-hidden="true"/></div><span className="section-kicker">WALLET CONNECTION</span>
      <h2>{address ? 'Wallet connected.' : 'Enter the Pegasus world.'}</h2>
      <p>{address ? address : 'Connect a browser wallet to create and trade tokens.'}</p>
      {launchpadChain.id === mainnet.id && <p className="wallet-warning" role="alert">Ethereum Mainnet uses real funds. This protocol is unaudited; verify contract addresses and every transaction before signing.</p>}
      {wrongNetwork && <p className="wallet-warning" role="status">Switch your wallet to {launchpadChain.name} to continue.</p>}
      {!isConnected && <button className="wallet-choice" onClick={() => void connectWallet()} disabled={isConnecting}>
        <Wallet size={25} aria-hidden="true"/><div><b>{isConnecting ? 'Connecting…' : 'Browser wallet'}</b><small>MetaMask or another injected EVM wallet</small></div><ArrowUpRight size={17} aria-hidden="true"/>
      </button>}
      {wrongNetwork && <button className="primary full" onClick={() => void switchToLaunchpadChain()} disabled={isSwitching}>{isSwitching ? 'Switching…' : `Switch to ${launchpadChain.name}`}</button>}
      {isConnected && !wrongNetwork && <button className="secondary full" onClick={() => { disconnect(); setWalletOpen(false); }}>Disconnect wallet</button>}
      {walletError && <p className="wallet-error" role="alert">{walletError}</p>}
      <div className="wallet-note">Network: <b>{launchpadChain.name}</b></div>
    </div></div>}
    {children}
  </>;
}
