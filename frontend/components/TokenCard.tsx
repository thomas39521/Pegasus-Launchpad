import Link from 'next/link';
import TokenArtwork from './TokenArtwork';
import type { LaunchToken } from '../lib/tokens';

export default function TokenCard({ token }: { token: LaunchToken }) {
  const badgeIcon = token.tone === 'green' ? '✦' : token.tone === 'orange' ? '🔥' : '✦';

  return (
    <article className="token-card">
      <div className="token-art">
        <TokenArtwork src={token.image} alt={`${token.name} token artwork`} />
        <div className="token-art-vignette" />
        <div className="art-shine" />
        <span className={`badge ${token.tone}`}>{badgeIcon} {token.badge}</span>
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
          <Link className="view" href={`/token/${token.symbol.toLowerCase()}`}>View Token <span>→</span></Link>
        </div>
      </div>
    </article>
  );
}
