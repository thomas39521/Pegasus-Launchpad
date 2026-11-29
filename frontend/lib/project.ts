import { formatUnits } from 'viem';
import type { LaunchToken } from './tokens';

export type IndexedProject = {
  projectId: string;
  name: string | null;
  symbol: string | null;
  tokenAddress: string;
  bondingCurveAddress: string;
  imageURI: string;
  initialPaymentLiquidity: string;
  graduationTarget: string;
  initialized: boolean;
  graduated: boolean;
};

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null;
}

function readString(value: Record<string, unknown>, key: string): string {
  const property = value[key];
  if (typeof property !== 'string') throw new Error(`Project response is missing ${key}.`);
  return property;
}

function readOptionalString(value: Record<string, unknown>, key: string): string | null {
  const property = value[key];
  if (property === null || property === undefined) return null;
  if (typeof property !== 'string') throw new Error(`Project response has an invalid ${key}.`);
  return property;
}

function readBoolean(value: Record<string, unknown>, key: string): boolean {
  const property = value[key];
  if (typeof property !== 'boolean') throw new Error(`Project response is missing ${key}.`);
  return property;
}

function formatPaymentAmount(raw: string): string {
  const amount = formatUnits(BigInt(raw), 6);
  return `$${Number(amount).toLocaleString('en-US', { maximumFractionDigits: 2 })}`;
}

export function normalizeProject(value: unknown): LaunchToken {
  if (!isRecord(value)) throw new Error('Project response must be an object.');

  const initialPayment = BigInt(readString(value, 'initialPaymentLiquidity'));
  const graduationTarget = BigInt(readString(value, 'graduationTarget'));
  const progress = graduationTarget > 0n
    ? Number((initialPayment * 100n) / graduationTarget)
    : 0;
  const initialized = readBoolean(value, 'initialized');
  const graduated = readBoolean(value, 'graduated');
  const imageURI = readString(value, 'imageURI');

  return {
    name: readOptionalString(value, 'name') ?? 'Unnamed Token',
    symbol: readOptionalString(value, 'symbol') ?? 'TOKEN',
    price: '—',
    change: graduated ? 'GRADUATED' : initialized ? 'LIVE' : 'NEW',
    progress: Math.min(100, progress),
    raised: formatPaymentAmount(readString(value, 'initialPaymentLiquidity')),
    target: formatPaymentAmount(readString(value, 'graduationTarget')),
    market: '—',
    volume: '—',
    holders: '—',
    image: imageURI || '/assets/token-art/pegasus.png',
    imageURI,
    badge: graduated ? 'Graduated' : initialized ? 'Live' : 'Created',
    tone: graduated ? 'orange' : initialized ? 'green' : 'gold',
    address: readString(value, 'tokenAddress'),
    curveAddress: readString(value, 'bondingCurveAddress'),
  };
}
