'use client';

import { useState } from 'react';
import { Search } from 'lucide-react';
import Shell from '../../components/Shell';
import TokenCard from '../../components/TokenCard';
import { tokens } from '../../lib/tokens';

export default function Explore() {
  const [query, setQuery] = useState('');
  const filteredTokens = tokens.filter(token =>
    `${token.name} ${token.symbol}`.toLowerCase().includes(query.toLowerCase())
  );

  return (
    <Shell>
      <main className="subpage">
        <div className="subhero">
          <span className="section-kicker">DISCOVER THE NEXT WAVE</span>
          <h1>Explore <span>Tokens</span></h1>
          <p>Find launches, compare momentum and enter before graduation.</p>
          <label className="bigsearch"><Search size={19} aria-hidden="true"/><input value={query} onChange={event => setQuery(event.target.value)} placeholder="Search by token name or symbol..." /></label>
        </div>
        <div className="chiprow">
          <button className="chip active">Trending</button>
          <button className="chip">Newest</button>
          <button className="chip">Near Graduation</button>
          <button className="chip">Graduated</button>
        </div>
        <div className="grid">
          {filteredTokens.map(token => <TokenCard token={token} key={token.symbol} />)}
        </div>
      </main>
    </Shell>
  );
}
