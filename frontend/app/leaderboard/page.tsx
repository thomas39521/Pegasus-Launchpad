import Link from 'next/link';
import Shell from '../../components/Shell';
import TokenArtwork from '../../components/TokenArtwork';
import { tokens } from '../../lib/tokens';

export default function Leaderboard() {
  return (
    <Shell>
      <main className="subpage">
        <div className="subhero compact">
          <span className="section-kicker">THE MARKET PULSE</span>
          <h1>Top <span>Launches</span></h1>
          <p>Rank projects by volume, momentum and community activity.</p>
        </div>
        <section className="leaderboard">
          {tokens.map((token, index) => (
            <div className="rank" key={token.symbol}>
              <b>#{index + 1}</b>
              <TokenArtwork src={token.image} alt={`${token.name} token artwork`} className="token-artwork--avatar" />
              <div><strong>{token.name}</strong><span>Active launch</span></div>
              <em>+{token.volume}</em>
              <strong className="gain">{token.change}</strong>
              <Link className="view" href={`/token/${token.symbol.toLowerCase()}`}>View →</Link>
            </div>
          ))}
        </section>
      </main>
    </Shell>
  );
}
