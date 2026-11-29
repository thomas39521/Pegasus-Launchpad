'use client';

import { useEffect, useRef, useState } from 'react';
import type { ChangeEvent, Dispatch, SetStateAction } from 'react';
import Link from 'next/link';
import { ArrowRight, LockKeyhole } from 'lucide-react';
import { decodeEventLog, parseUnits } from 'viem';
import type { Address } from 'viem';
import { useAccount, usePublicClient, useWriteContract } from 'wagmi';
import Shell from '../../components/Shell';
import TokenArtwork from '../../components/TokenArtwork';
import { tokens } from '../../lib/tokens';
import { FACTORY_ADDRESS, PAYMENT_TOKEN_ADDRESS, erc20Abi, factoryAbi, launchpadChain } from '../../lib/contracts';

const MAX_IMAGE_SIZE = 5 * 1024 * 1024;
const ACCEPTED_IMAGE_TYPES = new Set(['image/png', 'image/jpeg', 'image/webp']);

type PendingInitialization = {
  projectId: bigint;
  tokenAddress: Address;
  tokenAmount: bigint;
  paymentAmount: bigint;
  symbol: string;
};

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null;
}

function readImageDimensions(file: File): Promise<{ width: number; height: number }> {
  const objectUrl = URL.createObjectURL(file);

  return new Promise((resolve, reject) => {
    const image = new Image();
    image.onload = () => {
      URL.revokeObjectURL(objectUrl);
      resolve({ width: image.naturalWidth, height: image.naturalHeight });
    };
    image.onerror = () => {
      URL.revokeObjectURL(objectUrl);
      reject(new Error('This image could not be opened. Try a PNG, JPG, or WebP image.'));
    };
    image.src = objectUrl;
  });
}

function getStringProperty(value: unknown, key: string): string | undefined {
  if (!isRecord(value)) return undefined;
  const property = value[key];
  return typeof property === 'string' ? property : undefined;
}

function getLaunchErrorMessage(error: unknown): string {
  if (!(error instanceof Error)) return 'The launch transaction failed.';

  const message = error.message.toLowerCase();
  if (message.includes('not been authorized by the user') || message.includes('requested method and/or account')) {
    return `Your wallet has not authorized this site to send transactions. Disconnect and reconnect your browser wallet, select an account funded on ${launchpadChain.name}, and approve the connection.`;
  }
  if (message.includes('user rejected') || message.includes('user denied')) {
    return 'The wallet request was rejected. Retry and approve the transaction in your wallet.';
  }

  return error.message;
}

export default function Create() {
  const [alloc, setAlloc] = useState(30);
  const [liq, setLiq] = useState(40);
  const [treasury, setTreasury] = useState(20);
  const [tax, setTax] = useState(2);
  const [sellTax, setSellTax] = useState(2);
  const [tokenName, setTokenName] = useState('Pegasus Token');
  const [tokenSymbol, setTokenSymbol] = useState('PEG');
  const [initialSupply, setInitialSupply] = useState('1000000000');
  const [initialLiquidity, setInitialLiquidity] = useState('100');
  const [graduationTarget, setGraduationTarget] = useState('1000');
  const [imageFile, setImageFile] = useState<File | null>(null);
  const [imagePreview, setImagePreview] = useState<string | null>(null);
  const [imageDimensions, setImageDimensions] = useState<string | null>(null);
  const [imageURI, setImageURI] = useState<string | null>('ipfs://pegasus-local-test-artwork');
  const [uploadState, setUploadState] = useState<'idle' | 'uploading' | 'uploaded' | 'error'>('idle');
  const [uploadError, setUploadError] = useState('');
  const [launchStatus, setLaunchStatus] = useState('');
  const [launchError, setLaunchError] = useState('');
  const [step, setStep] = useState(1);
  const [pendingInitialization, setPendingInitialization] = useState<PendingInitialization | null>(null);
  const [createdProject, setCreatedProject] = useState<PendingInitialization | null>(null);
  const uploadRequestId = useRef(0);
  const uploadController = useRef<AbortController | null>(null);
  const { address, chainId } = useAccount();
  const publicClient = usePublicClient({ chainId: launchpadChain.id });
  const { writeContractAsync, isPending: walletIsPending } = useWriteContract();

  useEffect(() => {
    if (!imageFile) {
      setImagePreview(null);
      return;
    }

    const objectUrl = URL.createObjectURL(imageFile);
    setImagePreview(objectUrl);
    return () => URL.revokeObjectURL(objectUrl);
  }, [imageFile]);

  useEffect(() => () => {
    uploadRequestId.current += 1;
    uploadController.current?.abort();
  }, []);

  const allocations: Array<[string, number, Dispatch<SetStateAction<number>>]> = [
    ['Creator allocation', alloc, setAlloc],
    ['Liquidity', liq, setLiq],
    ['Treasury', treasury, setTreasury],
  ];
  const allocationOverage = alloc + liq + treasury > 100;
  const burn = Math.max(0, 100 - alloc - liq - treasury);
  const initialLiquidityValue = Number(initialLiquidity);
  const graduationTargetValue = Number(graduationTarget);
  const initialProgress = Number.isFinite(initialLiquidityValue) && Number.isFinite(graduationTargetValue) && graduationTargetValue > 0
    ? Math.min(100, Math.round((initialLiquidityValue / graduationTargetValue) * 100))
    : 0;

  async function initializeProject(project: PendingInitialization) {
    if (!address || !publicClient || !FACTORY_ADDRESS || !PAYMENT_TOKEN_ADDRESS) {
      throw new Error('Connect a wallet and configure the factory and payment token first.');
    }

    setPendingInitialization(project);
    setLaunchStatus('Approve the new token for initial curve funding…');
    const tokenApproval = await writeContractAsync({
      address: project.tokenAddress,
      abi: erc20Abi,
      functionName: 'approve',
      args: [FACTORY_ADDRESS, project.tokenAmount],
      chainId: launchpadChain.id,
    });
    const tokenApprovalReceipt = await publicClient.waitForTransactionReceipt({ hash: tokenApproval });
    if (tokenApprovalReceipt.status !== 'success') throw new Error('Token approval transaction reverted.');

    setLaunchStatus('Approve the payment token for initial curve funding…');
    const paymentApproval = await writeContractAsync({
      address: PAYMENT_TOKEN_ADDRESS,
      abi: erc20Abi,
      functionName: 'approve',
      args: [FACTORY_ADDRESS, project.paymentAmount],
      chainId: launchpadChain.id,
    });
    const paymentApprovalReceipt = await publicClient.waitForTransactionReceipt({ hash: paymentApproval });
    if (paymentApprovalReceipt.status !== 'success') throw new Error('Payment-token approval transaction reverted.');

    setLaunchStatus('Initialize the bonding curve…');
    const initializeHash = await writeContractAsync({
      address: FACTORY_ADDRESS,
      abi: factoryAbi,
      functionName: 'initializeProject',
      args: [project.projectId],
      chainId: launchpadChain.id,
    });
    const initializeReceipt = await publicClient.waitForTransactionReceipt({ hash: initializeHash });
    if (initializeReceipt.status !== 'success') throw new Error('Project initialization transaction reverted.');

    setPendingInitialization(null);
    setCreatedProject(project);
    setLaunchStatus('Project deployed and trading is initialized.');
  }

  async function launchProject() {
    setLaunchError('');
    try {
      if (pendingInitialization) {
        await initializeProject(pendingInitialization);
        return;
      }
      if (!address) throw new Error('Connect your wallet before launching a token.');
      if (chainId !== launchpadChain.id) throw new Error(`Switch your wallet to ${launchpadChain.name}.`);
      if (!publicClient || !FACTORY_ADDRESS || !PAYMENT_TOKEN_ADDRESS) {
        throw new Error('Configure the launchpad factory and payment-token addresses first.');
      }

      const cleanName = tokenName.trim();
      const cleanSymbol = tokenSymbol.trim().toUpperCase();
      const cleanImageURI = imageURI?.trim() ?? '';
      if (!cleanName || !cleanSymbol) throw new Error('Enter both a token name and symbol.');
      if (!cleanImageURI.startsWith('ipfs://') || cleanImageURI.length <= 7 || cleanImageURI.length > 128) {
        throw new Error('Enter a valid ipfs:// image URI (8–128 characters).');
      }
      if (alloc + liq + treasury > 100) throw new Error('Creator, liquidity, and treasury shares must total no more than 100%.');

      const tokenAmount = parseUnits(initialSupply.trim(), 18);
      const paymentDecimals = await publicClient.readContract({
        address: PAYMENT_TOKEN_ADDRESS,
        abi: erc20Abi,
        functionName: 'decimals',
      });
      const paymentAmount = parseUnits(initialLiquidity.trim(), paymentDecimals);
      const targetAmount = parseUnits(graduationTarget.trim(), paymentDecimals);
      if (tokenAmount <= 0n || paymentAmount <= 0n || targetAmount <= paymentAmount) {
        throw new Error('Supply and liquidity must be positive, and the graduation target must exceed initial liquidity.');
      }

      const factoryPaymentToken = await publicClient.readContract({
        address: FACTORY_ADDRESS,
        abi: factoryAbi,
        functionName: 'paymentToken',
      });
      if (factoryPaymentToken.toLowerCase() !== PAYMENT_TOKEN_ADDRESS.toLowerCase()) {
        throw new Error('The configured payment token does not match the token used by this factory.');
      }

      const paymentBalance = await publicClient.readContract({
        address: PAYMENT_TOKEN_ADDRESS,
        abi: erc20Abi,
        functionName: 'balanceOf',
        args: [address],
      });
      if (paymentBalance < paymentAmount) {
        throw new Error('Your wallet does not have enough payment tokens for the initial liquidity.');
      }

      setLaunchStatus('Confirm project creation in your wallet…');
      const createHash = await writeContractAsync({
        address: FACTORY_ADDRESS,
        abi: factoryAbi,
        functionName: 'createProject',
        args: [{
          tokenName: cleanName,
          tokenSymbol: cleanSymbol,
          initialTokenSupply: tokenAmount,
          initialPaymentLiquidity: paymentAmount,
          graduationTarget: targetAmount,
          treasury: address,
          liquidityReceiver: address,
          liquidityManager: address,
          buyTaxBps: BigInt(Math.round(tax * 100)),
          sellTaxBps: BigInt(Math.round(sellTax * 100)),
          creatorShareBps: BigInt(alloc * 100),
          treasuryShareBps: BigInt(treasury * 100),
          liquidityShareBps: BigInt(liq * 100),
          burnShareBps: BigInt(burn * 100),
          imageURI: cleanImageURI,
        }],
        chainId: launchpadChain.id,
      });
      setLaunchStatus('Waiting for project creation confirmation…');
      const createReceipt = await publicClient.waitForTransactionReceipt({ hash: createHash });
      if (createReceipt.status !== 'success') throw new Error('Project creation transaction reverted.');

      const factoryAddress = FACTORY_ADDRESS;
      if (!factoryAddress) throw new Error('The launchpad factory is not configured.');
      const creationLog = createReceipt.logs.find(log => log.address.toLowerCase() === factoryAddress.toLowerCase());
      if (!creationLog) throw new Error('The factory transaction did not emit ProjectCreated.');
      const decoded = decodeEventLog({
        abi: factoryAbi,
        eventName: 'ProjectCreated',
        data: creationLog.data,
        topics: creationLog.topics,
      });
      const project: PendingInitialization = {
        projectId: decoded.args.projectId,
        tokenAddress: decoded.args.token,
        tokenAmount,
        paymentAmount,
        symbol: cleanSymbol,
      };
      setPendingInitialization(project);
      await initializeProject(project);
    } catch (error) {
      setLaunchStatus('');
      setLaunchError(getLaunchErrorMessage(error));
    }
  }

  async function handleImageChange(event: ChangeEvent<HTMLInputElement>) {
    const file = event.currentTarget.files?.[0];
    event.currentTarget.value = '';
    if (!file) return;

    const requestId = ++uploadRequestId.current;
    uploadController.current?.abort();
    uploadController.current = null;
    setImageFile(null);
    setImageDimensions(null);
    setImageURI(null);
    setUploadError('');
    setUploadState('idle');

    if (!ACCEPTED_IMAGE_TYPES.has(file.type)) {
      setUploadState('error');
      setUploadError('Choose a PNG, JPG, or WebP image.');
      return;
    }
    if (file.size > MAX_IMAGE_SIZE) {
      setUploadState('error');
      setUploadError('The image must be 5 MB or smaller.');
      return;
    }

    try {
      const dimensions = await readImageDimensions(file);
      if (requestId !== uploadRequestId.current) return;

      setImageFile(file);
      setImageDimensions(`${dimensions.width} × ${dimensions.height}`);
      setUploadState('uploading');

      const controller = new AbortController();
      uploadController.current = controller;
      const formData = new FormData();
      formData.set('file', file, file.name);
      const response = await fetch('/api/token-artwork', {
        method: 'POST',
        body: formData,
        signal: controller.signal,
      });

      let payload: unknown;
      try {
        payload = await response.json();
      } catch {
        throw new Error('The IPFS upload service returned an invalid response.');
      }
      if (!response.ok) {
        throw new Error(getStringProperty(payload, 'error') ?? 'The IPFS image upload failed.');
      }

      const cid = getStringProperty(payload, 'cid');
      const uploadedURI = getStringProperty(payload, 'imageURI');
      if (!cid || !/^[a-zA-Z0-9]+$/.test(cid) || uploadedURI !== `ipfs://${cid}`) {
        throw new Error('The IPFS upload service did not return a valid image URI.');
      }

      if (requestId !== uploadRequestId.current) return;
      setImageURI(uploadedURI);
      setUploadState('uploaded');
    } catch (error) {
      if (requestId !== uploadRequestId.current) return;
      setUploadState('error');
      setUploadError(error instanceof Error ? error.message : 'The image upload failed.');
    } finally {
      if (requestId === uploadRequestId.current) uploadController.current = null;
    }
  }

  return (
    <Shell>
      <main className="subpage">
        <div className="subhero compact">
          <span className="section-kicker">CREATE A NEW PROJECT</span>
          <h1>Launch your <span>token.</span></h1>
          <p>Set up your token, review its economics, and deploy it to {launchpadChain.name}.</p>
        </div>
        <div className="wizard">
          <div className="wizard-main">
            <div className="steps">
              {(['Token', 'Economics', 'Review', 'Launch'] as const).map((label, index) => {
                const stepNumber = index + 1;
                return (
                  <button
                    key={label}
                    type="button"
                    className={step === stepNumber ? 'active' : step > stepNumber ? 'done' : ''}
                    aria-current={step === stepNumber ? 'step' : undefined}
                    onClick={() => setStep(stepNumber)}
                  >
                    {stepNumber} {label}
                  </button>
                );
              })}
            </div>
            <section className="formcard">
              {step === 1 && (
                <>
                  <h2>Token identity</h2>
                  <div className="formgrid">
                    <label>Token name<input value={tokenName} onChange={event => setTokenName(event.target.value)} /></label>
                    <label>Symbol<input value={tokenSymbol} onChange={event => setTokenSymbol(event.target.value)} /></label>
                    <div className="token-image-picker wide">
                      <div className="upload-image-preview">
                        {imagePreview
                          ? <TokenArtwork src={imagePreview} alt={`${tokenName || 'Token'} image preview`} />
                          : <span>Image preview</span>}
                      </div>
                      <div className="upload-image-details">
                        <strong>Token image</strong>
                        <p>512 × 512 recommended. Other dimensions are accepted without cropping.</p>
                        <p>PNG, JPG, or WebP · Max 5 MB{imageDimensions ? ` · ${imageDimensions}` : ''}</p>
                        <label className="image-uri-label">IPFS image URI<input value={imageURI ?? ''} onChange={event => setImageURI(event.target.value)} placeholder="ipfs://your-image-cid" /></label>
                        <label className="upload-button" htmlFor="token-image">Choose image</label>
                        <input
                          id="token-image"
                          className="upload-input"
                          type="file"
                          accept="image/png,image/jpeg,image/webp"
                          onChange={handleImageChange}
                        />
                        <p className={`upload-status ${uploadState}`} aria-live="polite">
                          {uploadState === 'uploading' && 'Uploading image to IPFS…'}
                          {uploadState === 'uploaded' && 'Image pinned to IPFS.'}
                          {uploadState === 'error' && uploadError}
                          {uploadState === 'idle' && 'Your image will be previewed here and uploaded to IPFS.'}
                        </p>
                        {imageURI && <code className="image-uri">{imageURI}</code>}
                      </div>
                    </div>
                  </div>
                </>
              )}
              {step === 2 && (
                <>
                  <h2>Supply and liquidity</h2>
                  <div className="formgrid">
                    <label>Initial supply<input inputMode="decimal" value={initialSupply} onChange={event => setInitialSupply(event.target.value)} /></label>
                    <label>Initial liquidity (payment token)<input inputMode="decimal" value={initialLiquidity} onChange={event => setInitialLiquidity(event.target.value)} /></label>
                    <label>Graduation target (payment token)<input inputMode="decimal" value={graduationTarget} onChange={event => setGraduationTarget(event.target.value)} /></label>
                  </div>
                  <h2>Tokenomics</h2>
                  <div className="splitbar">
                    <span style={{ width: `${alloc}%` }}>Creator {alloc}%</span>
                    <span style={{ width: `${liq}%` }}>Liquidity {liq}%</span>
                    <span style={{ width: `${treasury}%` }}>Treasury {treasury}%</span>
                    <span style={{ width: `${burn}%` }}>Burn {burn}%</span>
                  </div>
                  {allocations.map(([name, value, setValue]) => (
                    <label className="sliderrow" key={name}>
                      <span>{name}<b>{value}%</b></span>
                      <input type="range" min="0" max="70" value={value} onChange={event => setValue(Number(event.target.value))} />
                    </label>
                  ))}
                  {allocationOverage && <p className="wallet-error" role="alert">Creator, liquidity, and treasury shares cannot exceed 100%.</p>}
                  <h2>Trading tax</h2>
                  <label className="sliderrow">
                    <span>Buy tax <b>{tax}%</b></span>
                    <input type="range" min="0" max="5" step="0.5" value={tax} onChange={event => setTax(Number(event.target.value))} />
                  </label>
                  <label className="sliderrow">
                    <span>Sell tax <b>{sellTax}%</b></span>
                    <input type="range" min="0" max="5" step="0.5" value={sellTax} onChange={event => setSellTax(Number(event.target.value))} />
                  </label>
                </>
              )}
              {step === 3 && (
                <>
                  <h2>Review your launch</h2>
                  <div className="review-summary">
                    <div><span>Token</span><b>{tokenName || 'Unnamed'} ({tokenSymbol.toUpperCase() || '—'})</b></div>
                    <div><span>Initial supply</span><b>{initialSupply || '—'}</b></div>
                    <div><span>Initial liquidity</span><b>{initialLiquidity || '—'} payment tokens</b></div>
                    <div><span>Graduation target</span><b>{graduationTarget || '—'} payment tokens</b></div>
                    <div><span>Initial funding progress</span><b>{initialProgress}%</b></div>
                    <div><span>Allocation</span><b>Creator {alloc}% · Liquidity {liq}% · Treasury {treasury}% · Burn {burn}%</b></div>
                    <div><span>Trading tax</span><b>Buy {tax}% · Sell {sellTax}%</b></div>
                    <div><span>Token image</span><b>{imageURI || 'No IPFS image URI set'}</b></div>
                  </div>
                  <p className="notice"><LockKeyhole size={16} aria-hidden="true"/>Your connected wallet will be the creator, treasury, liquidity receiver, and liquidity manager.</p>
                  {imageURI === 'ipfs://pegasus-local-test-artwork' && <p className="muted">The default local-test URI is not a real image. Upload artwork or enter a real IPFS URI before publishing.</p>}
                </>
              )}
              {step === 4 && (
                <>
                  <h2>Deploy and initialize</h2>
                  <p className="muted">Your wallet will ask you to create the project, approve its initial funding, and initialize the bonding curve.</p>
                  {!address && <p className="notice">Connect your wallet using the header before launching.</p>}
                  {address && chainId !== launchpadChain.id && <p className="notice">Switch your wallet to {launchpadChain.name} before launching.</p>}
                  {launchStatus && <p className="upload-status uploading" role="status">{launchStatus}</p>}
                  {launchError && <p className="upload-status error" role="alert">{launchError}</p>}
                  {createdProject && <p className="upload-status uploaded" role="status">Token: {createdProject.tokenAddress} · Project #{createdProject.projectId.toString()} · <Link href={`/token/${createdProject.symbol.toLowerCase()}`}>Open project</Link></p>}
                  <button className="primary full" onClick={() => void launchProject()} disabled={walletIsPending || !address || chainId !== launchpadChain.id}>
                    {walletIsPending ? 'Confirm in wallet…' : pendingInitialization ? 'Complete initialization' : 'Create & initialize token'} <ArrowRight size={16} aria-hidden="true"/>
                  </button>
                </>
              )}
              <div className="wizard-actions">
                {step > 1 && <button className="secondary" type="button" onClick={() => setStep(step - 1)}>Back</button>}
                {step < 4 && <button className="primary" type="button" onClick={() => setStep(step + 1)}>{step === 3 ? 'Continue to launch' : 'Continue'} <ArrowRight size={16} aria-hidden="true"/></button>}
              </div>
            </section>
          </div>
          <aside className="preview">
            <span className="section-kicker">LIVE PREVIEW</span>
            <div className="preview-card">
              <div className="preview-art"><TokenArtwork src={imagePreview ?? tokens[0].image} alt={`${tokenName || 'Token'} token preview`} /></div>
              <h3>{tokenName || 'Token name'}</h3>
              <p>{tokenSymbol || 'SYMBOL'} · Launch preview</p>
              <div className="progress"><span style={{ width: `${initialProgress}%` }} /></div>
              <small>{initialProgress}% initial funding progress</small>
            </div>
          </aside>
        </div>
      </main>
    </Shell>
  );
}
