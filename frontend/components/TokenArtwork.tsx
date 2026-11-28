export default function TokenArtwork({src, alt, className}:{src:string;alt:string;className?:string}) {
  const resolved = src.startsWith('ipfs://')
    ? `https://ipfs.io/ipfs/${src.slice(7)}`
    : src;
  return <img className={className} src={resolved} alt={alt} loading="lazy" decoding="async" />;
}
