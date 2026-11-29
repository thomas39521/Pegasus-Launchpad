import type { LaunchToken } from './tokens';
import { normalizeProject } from './project';

const API_URL = process.env.NEXT_PUBLIC_API_URL || 'http://localhost:4000/api/v1';

type ProjectFilters = {
  page?: number;
  limit?: number;
  search?: string;
  initialized?: boolean;
  graduated?: boolean;
  signal?: AbortSignal;
};

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null;
}

export async function fetchProjects(filters: ProjectFilters = {}): Promise<{ items: LaunchToken[]; total: number }> {
  const { page = 1, limit = 24, signal, ...filtersToSend } = filters;
  const params = new URLSearchParams({ page: String(page), limit: String(limit) });
  if (filtersToSend.search) params.set('search', filtersToSend.search);
  if (filtersToSend.initialized !== undefined) params.set('initialized', String(filtersToSend.initialized));
  if (filtersToSend.graduated !== undefined) params.set('graduated', String(filtersToSend.graduated));

  const response = await fetch(`${API_URL}/projects?${params}`, { cache: 'no-store', signal });
  if (!response.ok) throw new Error(`Unable to load projects (HTTP ${response.status}).`);
  const payload: unknown = await response.json();
  if (!isRecord(payload) || !Array.isArray(payload.items) || typeof payload.total !== 'number') {
    throw new Error('The project API returned an invalid response.');
  }
  return { items: payload.items.map(normalizeProject), total: payload.total };
}

export async function fetchAllProjects(signal?: AbortSignal): Promise<LaunchToken[]> {
  const items: LaunchToken[] = [];
  let total = Number.POSITIVE_INFINITY;
  let page = 1;

  while (items.length < total) {
    const result = await fetchProjects({ page, limit: 100, signal });
    items.push(...result.items);
    total = result.total;
    if (items.length < total && result.items.length === 0) {
      throw new Error('The project API returned incomplete pagination.');
    }
    page += 1;
  }

  return items;
}

export type LeaderboardEntry = LaunchToken & {
  projectId: string;
  volume: string;
  tradeCount: number;
};

export async function fetchLeaderboard({ page = 1, limit = 20, signal }: {
  page?: number;
  limit?: number;
  signal?: AbortSignal;
} = {}): Promise<{ items: LeaderboardEntry[]; total: number }> {
  const params = new URLSearchParams({ page: String(page), limit: String(limit) });
  const response = await fetch(`${API_URL}/leaderboard?${params}`, { cache: 'no-store', signal });
  if (!response.ok) throw new Error(`Unable to load leaderboard (HTTP ${response.status}).`);

  const payload: unknown = await response.json();
  if (!isRecord(payload) || !Array.isArray(payload.items) || typeof payload.total !== 'number') {
    throw new Error('The leaderboard API returned an invalid response.');
  }

  const items = payload.items.map(value => {
    if (!isRecord(value) || typeof value.projectId !== 'string' || typeof value.volume !== 'string' || typeof value.tradeCount !== 'number') {
      throw new Error('The leaderboard API returned an invalid project entry.');
    }
    return {
      ...normalizeProject(value),
      projectId: value.projectId,
      volume: value.volume,
      tradeCount: value.tradeCount,
    };
  });
  return { items, total: payload.total };
}

export async function fetchProject(id: string, signal?: AbortSignal): Promise<LaunchToken> {
  const response = await fetch(`${API_URL}/projects/${encodeURIComponent(id)}`, { cache: 'no-store', signal });
  if (!response.ok) {
    if (response.status === 404) throw new Error('Project not found.');
    throw new Error(`Unable to load project (HTTP ${response.status}).`);
  }
  const payload: unknown = await response.json();
  return normalizeProject(payload);
}
