import Link from 'next/link';
import TokenArtwork from './TokenArtwork';
import type { LaunchToken } from '../lib/tokens';

export default function TokenCard({ token }: { token: LaunchToken }) {
  const badgeIcon = token.tone === 'orange' ? '🔥' : token.tone === 'gold' ? '✦' : '✧';
  return (
    <article className="token-card">
      <Link href={`/token/${token.symbol.toLowerCase()}`} className="token-art" aria-label={`Open ${token.name}`}>
        <TokenArtwork src={token.image} alt={`${token.name} token artwork`} />
        <div className="token-art-glass" />
        <div className="token-art-vignette" />
        <span className={`badge ${token.tone}`}>{badgeIcon} {token.badge}</span>
        <div className="art-label"><span>{token.symbol}</span><small>{token.name} Token</small></div>
      </Link>
      <div className="token-body">
        <div className="token-title">
          <div><h3>{token.name}</h3><p>{token.name} Token · <b>{token.symbol}</b></p></div>
          <strong>{token.change}</strong>
        </div>
        <div className="price">{token.price}</div>
        <div className="progress-head"><span>Graduation</span><b>{token.progress}%</b></div>
        <div className="progress"><span style={{ width: `${token.progress}%` }} /></div>
        <div className="raised"><span>{token.raised} / {token.target}</span><b>{token.progress}%</b></div>
        <div className="metrics">
          <div><b>{token.market}</b><span>Market Cap</span></div>
          <div><b>{token.volume}</b><span>Volume</span></div>
          <div><b>{token.holders}</b><span>Holders</span></div>
        </div>
        <Link className="view" href={`/token/${token.symbol.toLowerCase()}`}>View Token <span>→</span></Link>
      </div>
    </article>
  );
}
