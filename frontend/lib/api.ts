import type { LaunchToken } from './tokens';

const API_URL = process.env.NEXT_PUBLIC_API_URL || 'http://localhost:4000/api/v1';

export async function fetchProjects(page = 1, limit = 24): Promise<{items: LaunchToken[]; total: number}> {
  const response = await fetch(`${API_URL}/projects?page=${page}&limit=${limit}`, { cache: 'no-store' });
  if (!response.ok) throw new Error('Unable to load projects');
  return response.json();
}

export async function fetchProject(id: string): Promise<LaunchToken> {
  const response = await fetch(`${API_URL}/projects/${encodeURIComponent(id)}`, { cache: 'no-store' });
  if (!response.ok) throw new Error('Project not found');
  return response.json();
}
