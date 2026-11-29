import Link from 'next/link';
import { ArrowLeft, ArrowRight } from 'lucide-react';
import { notFound } from 'next/navigation';
import Shell from '../../../components/Shell';
import { getGuide, guides } from '../../../lib/docs';

export function generateStaticParams() {
  return guides.map(({ slug }) => ({ slug }));
}

export default async function GuidePage({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params;
  const guide = getGuide(slug);
  if (!guide) notFound();

  const guideIndex = guides.findIndex(item => item.slug === slug);
  const previous = guides[guideIndex - 1];
  const next = guides[guideIndex + 1];

  return (
    <Shell>
      <main className="subpage guide-page">
        <Link className="secondary guide-back" href="/docs"><ArrowLeft size={16} aria-hidden="true"/>All guides</Link>
        <header className="subhero compact">
          <span className="section-kicker">PEGASUS DOCUMENTATION · {String(guideIndex + 1).padStart(2, '0')}</span>
          <h1>{guide.title}</h1>
          <p>{guide.summary}</p>
          <span className="guide-status-pill">{guide.status}</span>
        </header>
        <article className="guide-content">
          {guide.sections.map(section => (
            <section className="guide-section" key={section.heading}>
              <h2>{section.heading}</h2>
              {section.paragraphs.map(paragraph => <p key={paragraph}>{paragraph}</p>)}
              {section.bullets && (
                <ul>{section.bullets.map(item => <li key={item}>{item}</li>)}</ul>
              )}
              {section.code && <pre><code>{section.code}</code></pre>}
              {section.callout && <p className="guide-callout">{section.callout}</p>}
            </section>
          ))}
          <nav className="guide-pagination" aria-label="Guide navigation">
            {previous
              ? <Link className="secondary" href={`/docs/${previous.slug}`}><ArrowLeft size={15} aria-hidden="true"/>{previous.title}</Link>
              : <span/>}
            {next
              ? <Link className="secondary" href={`/docs/${next.slug}`}>{next.title}<ArrowRight size={15} aria-hidden="true"/></Link>
              : <Link className="secondary" href="/docs">All guides<ArrowRight size={15} aria-hidden="true"/></Link>}
          </nav>
        </article>
      </main>
    </Shell>
  );
}
