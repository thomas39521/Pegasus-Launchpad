'use client';

import { useEffect, useState } from 'react';
import TokenCard from './TokenCard';
import { fetchProjects } from '../lib/api';
import type { LaunchToken } from '../lib/tokens';

export type ProjectStatus = 'all' | 'created' | 'live' | 'graduated';

export default function ProjectGrid({
  query = '',
  status = 'all',
  limit = 24,
}: {
  query?: string;
  status?: ProjectStatus;
  limit?: number;
}) {
  const [projects, setProjects] = useState<LaunchToken[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  useEffect(() => {
    const controller = new AbortController();
    const timer = window.setTimeout(() => {
      setLoading(true);
      setError('');

      const initialized = status === 'created' ? false : status === 'live' || status === 'graduated' ? true : undefined;
      const graduated = status === 'graduated' ? true : status === 'live' ? false : undefined;

      void fetchProjects({ limit, search: query.trim() || undefined, initialized, graduated, signal: controller.signal })
        .then(result => setProjects(result.items))
        .catch(loadError => {
          if (!controller.signal.aborted) {
            setError(loadError instanceof Error ? loadError.message : 'Unable to load launches.');
          }
        })
        .finally(() => {
          if (!controller.signal.aborted) setLoading(false);
        });
    }, 200);

    return () => {
      window.clearTimeout(timer);
      controller.abort();
    };
  }, [limit, query, status]);

  if (loading) return <p className="project-state" role="status">Loading on-chain launches…</p>;
  if (error) return <p className="project-state error" role="alert">{error}</p>;
  if (projects.length === 0) return <p className="project-state">No launches have been indexed yet.</p>;

  return <div className="grid">{projects.map(project => <TokenCard token={project} key={`${project.address}-${project.symbol}`} />)}</div>;
}
