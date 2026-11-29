import { ArrowRight, Flame } from 'lucide-react';
import Shell from '../../components/Shell';
import TokenArtwork from '../../components/TokenArtwork';
import { tokens } from '../../lib/tokens';

const token = tokens[0];

export default function Presales(){return <Shell><main className="subpage"><div className="subhero compact"><span className="section-kicker">EARLY ACCESS</span><h1>Token <span>Presales</span></h1><p>Participate in verified token launches and track allocations.</p></div><section className="sale"><div className="sale-art"><TokenArtwork src={token.image} alt={`${token.name} token artwork`}/></div><div><span className="badge orange"><Flame size={13} aria-hidden="true"/>Live</span><h2>{token.name} Presale</h2><p>742,800 USDC raised of 1,000,000 USDC</p><div className="progress"><span style={{width:'74%'}}/></div><div className="raised"><span>1,842 participants</span><b>74%</b></div><button className="primary">Buy Allocation <ArrowRight size={16} aria-hidden="true"/></button></div></section></main></Shell>}
