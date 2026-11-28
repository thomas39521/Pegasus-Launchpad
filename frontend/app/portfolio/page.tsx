import Shell from '../../components/Shell';
import TokenArtwork from '../../components/TokenArtwork';
import { tokens } from '../../lib/tokens';

const holdingAmounts = [48200, 12400, 7200];
const holdingValues = [7240, 3120, 2122];

export default function Portfolio() {
  return (
    <Shell>
      <main className="subpage">
        <div className="subhero compact">
          <span className="section-kicker">YOUR ON-CHAIN POSITION</span>
          <h1>My <span>Portfolio</span></h1>
          <p>Track balances, positions, claims and launch activity in one place.</p>
        </div>
        <div className="portfolio-grid">
          <div className="balance"><span>Total portfolio</span><b>$12,482.42</b><small>+18.4% this month</small></div>
          <div className="balance"><span>Tokens</span><b>14</b><small>6 active positions</small></div>
          <div className="balance"><span>Claimable</span><b>10,842 PEG</b><small>3 vesting schedules</small></div>
        </div>
        <section className="tablecard">
          <h2>Holdings</h2>
          {tokens.slice(0, 3).map((token, index) => (
            <div className="holding" key={token.symbol}>
              <TokenArtwork src={token.image} alt={`${token.name} token artwork`} className="token-artwork--avatar" />
              <div><b>{token.symbol} · {token.name}</b><span>{holdingAmounts[index].toLocaleString()} tokens</span></div>
              <strong>${holdingValues[index].toLocaleString()}</strong>
            </div>
          ))}
        </section>
      </main>
    </Shell>
  );
}
