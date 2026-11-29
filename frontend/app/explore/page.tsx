'use client';

import { useState } from 'react';
import { Search } from 'lucide-react';
import Shell from '../../components/Shell';
import ProjectGrid from '../../components/ProjectGrid';
import type { ProjectStatus } from '../../components/ProjectGrid';

export default function Explore() {
  const [query, setQuery] = useState('');
  const [status, setStatus] = useState<ProjectStatus>('all');
  const filters: Array<{ label: string; value: ProjectStatus }> = [
    { label: 'All launches', value: 'all' },
    { label: 'Created', value: 'created' },
    { label: 'Live', value: 'live' },
    { label: 'Graduated', value: 'graduated' },
  ];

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
          {filters.map(filter => <button key={filter.value} className={`chip ${status === filter.value ? 'active' : ''}`} onClick={() => setStatus(filter.value)}>{filter.label}</button>)}
        </div>
        <ProjectGrid query={query} status={status}/>
      </main>
    </Shell>
  );
}
