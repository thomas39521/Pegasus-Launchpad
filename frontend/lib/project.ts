import type { LaunchToken } from './tokens';

export function normalizeProject(p:any): LaunchToken {
  const initial = Number(p.initialPaymentLiquidity || 0);
  const target = Number(p.graduationTarget || 1);
  const progress = Math.min(100, Math.round(initial / target * 100));
  return {
    name:p.name || p.symbol || 'Unnamed Token',
    symbol:p.symbol || 'TOKEN',
    price:'—', change:p.initialized ? 'LIVE' : 'NEW',
    progress, raised:`${p.initialPaymentLiquidity ?? '0'}`, target:`${p.graduationTarget ?? '0'}`,
    market:'—', volume:'—', holders:'—',
    image:p.imageURI || '/assets/token-art/pegasus.png',
    imageURI:p.imageURI, badge:p.initialized?'Live':'New', tone:p.initialized?'green':'gold',
    address:p.tokenAddress, curveAddress:p.bondingCurveAddress,
  };
}
