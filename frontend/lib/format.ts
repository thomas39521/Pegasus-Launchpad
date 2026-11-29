import { formatUnits } from 'viem';

export function formatTokenAmount(amount: bigint, decimals: number, fractionDigits = 4): string {
  const [whole, fraction = ''] = formatUnits(amount, decimals).split('.');
  const visibleFraction = fraction.slice(0, fractionDigits).replace(/0+$/, '');
  return `${BigInt(whole).toLocaleString('en-US')}${visibleFraction ? `.${visibleFraction}` : ''}`;
}
