'use client';

import { useEffect, useState } from 'react';
import type { ChangeEvent } from 'react';
import Shell from '../../components/Shell';
import TokenArtwork from '../../components/TokenArtwork';
import { FACTORY_ADDRESS, PAYMENT_TOKEN_ADDRESS, erc20Abi, factoryAbi } from '../../lib/contracts';
import { useAccount, usePublicClient, useWriteContract } from 'wagmi';
import { decodeEventLog, parseUnits } from 'viem';

const MAX_IMAGE_SIZE = 2 * 1024 * 1024;
const IMAGE_SIZE = 512;
const ACCEPTED_IMAGE_TYPES = new Set(['image/png', 'image/jpeg', 'image/webp']);

function readImageDimensions(file: File): Promise<{ width: number; height: number }> {
  const url = URL.createObjectURL(file);
  return new Promise((resolve, reject) => {
    const image = new Image();
    image.onload = () => { URL.revokeObjectURL(url); resolve({width:image.naturalWidth,height:image.naturalHeight}); };
    image.onerror = () => { URL.revokeObjectURL(url); reject(new Error('The image could not be decoded.')); };
    image.src = url;
  });
}

export default function Create() {
  const { address, isConnected } = useAccount();
  const publicClient = usePublicClient();
  const { writeContractAsync } = useWriteContract();
  const [tokenName, setTokenName] = useState('Pegasus Token');
  const [tokenSymbol, setTokenSymbol] = useState('PEG');
  const [supply, setSupply] = useState('100000000');
  const [initialLiquidity, setInitialLiquidity] = useState('10000');
  const [graduationTarget, setGraduationTarget] = useState('100000');
  const [buyTax, setBuyTax] = useState(2);
  const [sellTax, setSellTax] = useState(3);
  const [imageFile, setImageFile] = useState<File|null>(null);
  const [imagePreview, setImagePreview] = useState<string|null>(null);
  const [imageURI, setImageURI] = useState('');
  const [imageStatus, setImageStatus] = useState('');
  const [error, setError] = useState('');
  const [launching, setLaunching] = useState(false);
  const [launched, setLaunched] = useState<{projectId?:string;token?:string;curve?:string}>({});

  useEffect(() => () => { if (imagePreview?.startsWith('blob:')) URL.revokeObjectURL(imagePreview); }, [imagePreview]);

  async function chooseImage(event: ChangeEvent<HTMLInputElement>) {
    const file = event.currentTarget.files?.[0];
    event.currentTarget.value = '';
    if (!file) return;
    setError(''); setImageURI(''); setImageStatus('');
    if (!ACCEPTED_IMAGE_TYPES.has(file.type)) { setError('Use PNG, JPG, or WebP.'); return; }
    if (file.size > MAX_IMAGE_SIZE) { setError('Image must be 2 MB or smaller.'); return; }
    const {width,height} = await readImageDimensions(file);
    if (width !== IMAGE_SIZE || height !== IMAGE_SIZE) {
      setError(`Image must be exactly ${IMAGE_SIZE} × ${IMAGE_SIZE}px.`);
      return;
    }
    if (imagePreview?.startsWith('blob:')) URL.revokeObjectURL(imagePreview);
    setImageFile(file);
    setImagePreview(URL.createObjectURL(file));
    setImageStatus('Uploading to IPFS…');
    try {
      const signed = await fetch('/api/token-artwork', {method:'POST'}).then(r=>r.json());
      if (!signed.uploadURL) throw new Error(signed.error || 'Could not prepare IPFS upload.');
      const form = new FormData();
      form.set('file', file, file.name);
      form.set('network','public');
      const uploaded = await fetch(signed.uploadURL, {method:'POST',body:form}).then(async r => {
        const body = await r.json();
        if (!r.ok) throw new Error(body?.error || 'IPFS upload failed.');
        return body;
      });
      const cid = uploaded?.data?.cid;
      if (!cid) throw new Error('IPFS provider did not return a CID.');
      setImageURI(`ipfs://${cid}`);
      setImageStatus('✓ Uploaded. The CID will be written into the token contract.');
    } catch (e) {
      setImageStatus('');
      setError(e instanceof Error ? e.message : 'Image upload failed.');
    }
  }

  async function launch() {
    setError('');
    if (!isConnected || !address) { setError('Connect your wallet first.'); return; }
    if (!FACTORY_ADDRESS) { setError('NEXT_PUBLIC_FACTORY_ADDRESS is not configured.'); return; }
    if (!PAYMENT_TOKEN_ADDRESS) { setError('NEXT_PUBLIC_PAYMENT_TOKEN_ADDRESS is not configured.'); return; }
    if (!imageURI) { setError('Upload a valid 512 × 512 token image first.'); return; }
    if (!publicClient) { setError('Blockchain client is unavailable.'); return; }
    setLaunching(true);
    try {
      const supplyUnits = parseUnits(supply, 18);
      const liquidityUnits = parseUnits(initialLiquidity, 6);
      const targetUnits = parseUnits(graduationTarget, 6);
      const distribution = [4000n, 3000n, 2000n, 1000n] as const;

      const createHash = await writeContractAsync({
        address: FACTORY_ADDRESS, abi: factoryAbi, functionName: 'createProject',
        args: [{
          tokenName, tokenSymbol, initialTokenSupply: supplyUnits, initialPaymentLiquidity: liquidityUnits,
          graduationTarget: targetUnits, treasury: address, liquidityReceiver: address, liquidityManager: address,
          buyTaxBps: BigInt(Math.round(buyTax * 100)), sellTaxBps: BigInt(Math.round(sellTax * 100)),
          creatorShareBps: distribution[0], treasuryShareBps: distribution[1],
          liquidityShareBps: distribution[2], burnShareBps: distribution[3], imageURI,
        }]
      });
      const createReceipt = await publicClient.waitForTransactionReceipt({hash:createHash});
      const factoryLog = createReceipt.logs.find(log => log.address.toLowerCase() === FACTORY_ADDRESS.toLowerCase());
      if (!factoryLog) throw new Error('ProjectCreated event was not found in the transaction receipt.');
      const decoded = decodeEventLog({abi: factoryAbi, data: factoryLog.data, topics: factoryLog.topics});
      if (decoded.eventName !== 'ProjectCreated') throw new Error('Unexpected factory event.');
      const projectId = decoded.args.projectId as bigint;
      const tokenAddress = decoded.args.token as `0x${string}`;
      const curveAddress = decoded.args.bondingCurve as `0x${string}`;

      setImageStatus('Project created. Approving initial token supply…');
      const tokenApproveHash = await writeContractAsync({
        address: tokenAddress, abi: erc20Abi, functionName: 'approve',
        args: [FACTORY_ADDRESS, supplyUnits]
      });
      await publicClient.waitForTransactionReceipt({hash:tokenApproveHash});

      setImageStatus('Approving initial USDC liquidity…');
      const paymentApproveHash = await writeContractAsync({
        address: PAYMENT_TOKEN_ADDRESS, abi: erc20Abi, functionName: 'approve',
        args: [FACTORY_ADDRESS, liquidityUnits]
      });
      await publicClient.waitForTransactionReceipt({hash:paymentApproveHash});

      setImageStatus('Initializing the bonding curve…');
      const initHash = await writeContractAsync({
        address: FACTORY_ADDRESS, abi: factoryAbi, functionName: 'initializeProject', args: [projectId]
      });
      await publicClient.waitForTransactionReceipt({hash:initHash});

      setLaunched({projectId: projectId.toString(), token: tokenAddress, curve: curveAddress});
      setImageStatus(`Launch complete. Token ${tokenAddress.slice(0,8)}…${tokenAddress.slice(-6)} is live.`);
      
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Launch transaction failed.');
    } finally {
      setLaunching(false);
    }
  }

  return <Shell><main className="subpage">
    <div className="subhero compact">
      <span className="section-kicker">CREATE A NEW PROJECT</span>
      <h1>Launch your <span>token.</span></h1>
      <p>Create a real LaunchToken. Your 512 × 512 artwork is uploaded to IPFS and its CID is permanently written to the token.</p>
    </div>
    <div className="wizard">
      <div className="wizard-main">
        <div className="steps"><b className="active">1 Token</b><b>2 Economics</b><b>3 Review</b><b>4 Launch</b></div>
        <section className="formcard">
          <h2>Token Identity</h2>
          <div className="formgrid">
            <label>Token name<input value={tokenName} onChange={e=>setTokenName(e.target.value)} /></label>
            <label>Symbol<input value={tokenSymbol} onChange={e=>setTokenSymbol(e.target.value.toUpperCase().slice(0,12))} /></label>
            <label className="wide">Initial supply<input value={supply} onChange={e=>setSupply(e.target.value.replace(/[^\d]/g,''))} /></label>
            <div className="token-image-picker wide">
              <div className="upload-image-preview">{imagePreview ? <TokenArtwork src={imagePreview} alt="Token image preview"/> : <span>512 × 512 preview</span>}</div>
              <div className="upload-image-details">
                <strong>Token image</strong>
                <p>Exactly 512 × 512 pixels · PNG, JPG, or WebP · maximum 2 MB.</p>
                <label className="upload-button" htmlFor="token-image">Choose image</label>
                <input id="token-image" className="upload-input" type="file" accept="image/png,image/jpeg,image/webp" onChange={chooseImage}/>
                <p className="upload-status" aria-live="polite">{imageStatus}</p>
                {imageURI && <code className="image-uri">{imageURI}</code>}
              </div>
            </div>
          </div>
          <h2>Launch Economics</h2>
          <div className="formgrid">
            <label>Initial payment liquidity<input value={initialLiquidity} onChange={e=>setInitialLiquidity(e.target.value.replace(/[^\d.]/g,''))}/><small>USDC</small></label>
            <label>Graduation target<input value={graduationTarget} onChange={e=>setGraduationTarget(e.target.value.replace(/[^\d.]/g,''))}/><small>USDC</small></label>
          </div>
          <label className="sliderrow"><span>Buy tax <b>{buyTax}%</b></span><input type="range" min="0" max="5" step=".5" value={buyTax} onChange={e=>setBuyTax(Number(e.target.value))}/></label>
          <label className="sliderrow"><span>Sell tax <b>{sellTax}%</b></span><input type="range" min="0" max="5" step=".5" value={sellTax} onChange={e=>setSellTax(Number(e.target.value))}/></label>
          <div className="splitbar"><span style={{width:'40%'}}>Creator 40%</span><span style={{width:'30%'}}>Treasury 30%</span><span style={{width:'20%'}}>Liquidity 20%</span><span style={{width:'10%'}}>Burn 10%</span></div>
          <div className="notice">After creation, the token's image URI is immutable. Financial controls are enforced by the Solidity contracts; the UI cannot override them.</div>
          {error && <div className="error-box">{error}</div>}
          {launched.token && <div className="success-box">Token created: {launched.token}</div>}
          <button className="primary full" onClick={launch} disabled={launching}>{launching ? 'Waiting for wallet…' : isConnected ? 'Create Token On-Chain →' : 'Connect Wallet to Launch'}</button>
        </section>
      </div>
      <aside className="preview">
        <span className="section-kicker">LIVE PREVIEW</span>
        <div className="preview-card">
          <div className="preview-art"><TokenArtwork src={imagePreview ?? '/assets/token-art/pegasus.png'} alt={`${tokenName} token preview`}/></div>
          <h3>{tokenName || 'Token name'}</h3><p>{tokenSymbol || 'SYMBOL'} · LaunchToken</p>
          <div className="progress"><span style={{width:'32%'}}/></div><small>Ready for launch</small>
        </div>
      </aside>
    </div>
  </main></Shell>;
}
