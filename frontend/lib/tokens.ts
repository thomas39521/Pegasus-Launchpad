export type LaunchToken = {
  name: string;
  symbol: string;
  price: string;
  change: string;
  progress: number;
  raised: string;
  target: string;
  market: string;
  volume: string;
  holders: string;
  image: string;
  badge: string;
  tone: 'green' | 'orange' | 'gold';
  address?: string;
  curveAddress?: string;
  imageURI?: string;
  initialized?: boolean;
};

export const tokens: LaunchToken[] = [
  {
    name: 'Pegasus',
    symbol: 'PEG',
    price: '$0.002481',
    change: '+24.8%',
    progress: 74,
    raised: '$74.2K',
    target: '$100K',
    market: '$2.48M',
    volume: '$842K',
    holders: '4,821',
    image: '/assets/token-art/pegasus.png',
    badge: 'Live',
    tone: 'green',
  },
  {
    name: 'Shiba Dream',
    symbol: 'SHIBD',
    price: '$0.001842',
    change: '+32.1%',
    progress: 68,
    raised: '$68.4K',
    target: '$100K',
    market: '$1.84M',
    volume: '$721K',
    holders: '3,920',
    image: '/assets/token-art/shiba.png',
    badge: 'Trending',
    tone: 'orange',
  },
  {
    name: 'DragonRise',
    symbol: 'DRGN',
    price: '$0.012763',
    change: '+18.9%',
    progress: 56,
    raised: '$56.3K',
    target: '$100K',
    market: '$3.12M',
    volume: '$632K',
    holders: '5,120',
    image: '/assets/token-art/dragon.png',
    badge: 'New',
    tone: 'gold',
  },
  {
    name: 'Pengu',
    symbol: 'PENGU',
    price: '$0.004271',
    change: '+12.3%',
    progress: 82,
    raised: '$82.1K',
    target: '$100K',
    market: '$1.27M',
    volume: '$421K',
    holders: '2,771',
    image: '/assets/token-art/pengu.png',
    badge: 'Trending',
    tone: 'orange',
  },
];

export function getTokenBySymbol(symbol: string): LaunchToken {
  return tokens.find(token => token.symbol.toLowerCase() === symbol.toLowerCase()) ?? tokens[0];
}
