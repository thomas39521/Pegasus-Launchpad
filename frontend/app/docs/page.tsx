import Link from 'next/link';
import { ArrowRight } from 'lucide-react';
import Shell from '../../components/Shell';
import { guides } from '../../lib/docs';

export default function Docs() {
  return (
    <Shell>
      <main className="subpage docs">
        <div className="subhero compact">
          <span className="section-kicker">PEGASUS DOCUMENTATION</span>
          <h1>Build with <span>Pegasus.</span></h1>
          <p>Guides for the launchpad’s live Anvil flow, contracts, and features that are still demo-only.</p>
        </div>
        <div className="docgrid">
          {guides.map((guide, index) => (
            <article key={guide.slug}>
              <span>{String(index + 1).padStart(2, '0')}</span>
              <h3>{guide.title}</h3>
              <p>{guide.summary}</p>
              <small className="guide-status">{guide.status}</small>
              <Link href={`/docs/${guide.slug}`}>Read guide <ArrowRight size={14} aria-hidden="true"/></Link>
            </article>
          ))}
        </div>
      </main>
    </Shell>
  );
}
