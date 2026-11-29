type TokenArtworkProps = {
  src: string;
  alt: string;
  className?: string;
};

export default function TokenArtwork({ src, alt, className = '' }: TokenArtworkProps) {
  const imageSrc = src.startsWith('ipfs://')
    ? `https://gateway.pinata.cloud/ipfs/${src.slice('ipfs://'.length).replace(/^ipfs\//, '')}`
    : src;

  return (
    <div className={`token-artwork ${className}`.trim()}>
      <div className="token-artwork-backdrop" style={{ backgroundImage: `url("${imageSrc}")` }} aria-hidden="true" />
      <img className="token-artwork-image" src={imageSrc} alt={alt} />
    </div>
  );
}
