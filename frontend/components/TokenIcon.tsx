'use client';
export function TokenIcon({symbol,variant=0,size='md'}:{symbol:string;variant?:number;size?:'sm'|'md'|'lg'}){return <span className={`tokenIcon ${size} v${variant%6}`} aria-label={symbol}>{symbol.slice(0,1).toUpperCase()}</span>}
