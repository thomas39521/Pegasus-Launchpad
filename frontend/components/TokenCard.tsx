import Link from 'next/link';
import { ArrowRight, Flame, Sparkles } from 'lucide-react';
import TokenArtwork from './TokenArtwork';
import type { LaunchToken } from '../lib/tokens';

export default function TokenCard({ token }: { token: LaunchToken }) {
  const BadgeIcon = token.tone === 'orange' ? Flame : Sparkles;

  return (
    <article className="token-card">
      <div className="token-art">
        <TokenArtwork src={token.image} alt={`${token.name} token artwork`} />
        <div className="token-art-vignette" />
        <div className="art-shine" />
        <span className={`badge ${token.tone}`}><BadgeIcon size={12} aria-hidden="true"/>{token.badge}</span>
        <div className="art-label"><span>{token.symbol}</span><small>{token.name} Token</small></div>
      </div>
      <div className="token-body">
        <div className="token-price-row"><div className="price">{token.price}</div><strong>{token.change}</strong></div>
        <div className="graduation-row"><div className="progress"><span style={{ width: `${token.progress}%` }} /></div><b>{token.progress}%</b></div>
        <div className="raised"><span>{token.raised} / {token.target}</span></div>
        <div className="metrics">
          <div><b>{token.market}</b><span>Market Cap</span></div>
          <div><b>{token.volume}</b><span>Volume</span></div>
          <div><b>{token.holders}</b><span>Holders</span></div>
          <Link className="view" href={`/token/${token.symbol.toLowerCase()}`}>View Token <ArrowRight size={14} aria-hidden="true"/></Link>
        </div>
      </div>
    </article>
  );
}
