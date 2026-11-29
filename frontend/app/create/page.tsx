'use client';

import { useEffect, useRef, useState } from 'react';
import type { ChangeEvent, Dispatch, SetStateAction } from 'react';
import { ArrowRight, LockKeyhole } from 'lucide-react';
import Shell from '../../components/Shell';
import TokenArtwork from '../../components/TokenArtwork';
import { tokens } from '../../lib/tokens';

const MAX_IMAGE_SIZE = 5 * 1024 * 1024;
const ACCEPTED_IMAGE_TYPES = new Set(['image/png', 'image/jpeg', 'image/webp']);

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

function getRecordProperty(value: unknown, key: string): Record<string, unknown> | undefined {
  if (!isRecord(value)) return undefined;
  const property = value[key];
  return isRecord(property) ? property : undefined;
}

export default function Create() {
  const [alloc, setAlloc] = useState(30);
  const [liq, setLiq] = useState(40);
  const [treasury, setTreasury] = useState(20);
  const [tax, setTax] = useState(2);
  const [tokenName, setTokenName] = useState('Pegasus Token');
  const [tokenSymbol, setTokenSymbol] = useState('PEG');
  const [imageFile, setImageFile] = useState<File | null>(null);
  const [imagePreview, setImagePreview] = useState<string | null>(null);
  const [imageDimensions, setImageDimensions] = useState<string | null>(null);
  const [imageURI, setImageURI] = useState<string | null>(null);
  const [uploadState, setUploadState] = useState<'idle' | 'uploading' | 'uploaded' | 'error'>('idle');
  const [uploadError, setUploadError] = useState('');
  const uploadRequestId = useRef(0);
  const uploadController = useRef<AbortController | null>(null);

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
      const signedResponse = await fetch('/api/token-artwork', {
        method: 'POST',
        signal: controller.signal,
      });

      let signedPayload: unknown;
      try {
        signedPayload = await signedResponse.json();
      } catch {
        throw new Error('The IPFS upload service returned an invalid response.');
      }
      if (!signedResponse.ok) {
        throw new Error(getStringProperty(signedPayload, 'error') ?? 'Could not prepare an IPFS upload.');
      }
      const uploadURL = getStringProperty(signedPayload, 'uploadURL');
      if (!uploadURL?.startsWith('https://')) {
        throw new Error('The IPFS upload service did not return a valid temporary upload URL.');
      }

      const formData = new FormData();
      formData.set('file', file, file.name);
      formData.set('network', 'public');
      const response = await fetch(uploadURL, {
        method: 'POST',
        body: formData,
        signal: controller.signal,
      });

      let payload: unknown;
      try {
        payload = await response.json();
      } catch {
        throw new Error('The image upload service returned an invalid response.');
      }

      if (!response.ok) {
        throw new Error(`The IPFS provider rejected the image upload (HTTP ${response.status}).`);
      }

      const cid = getStringProperty(getRecordProperty(payload, 'data'), 'cid');
      if (!cid || !/^[a-zA-Z0-9]+$/.test(cid)) {
        throw new Error('The IPFS provider did not return a valid content identifier.');
      }

      if (requestId !== uploadRequestId.current) return;
      setImageURI(`ipfs://${cid}`);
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
          <p>Upload token art for a live preview and IPFS storage. The on-chain launch flow still needs to be connected.</p>
        </div>
        <div className="wizard">
          <div className="wizard-main">
            <div className="steps"><b className="done">1 Token</b><b className="active">2 Economics</b><b>3 Review</b><b>4 Launch</b></div>
            <section className="formcard">
              <h2>Token Identity</h2>
              <div className="formgrid">
                <label>Token name<input value={tokenName} onChange={event => setTokenName(event.target.value)} /></label>
                <label>Symbol<input value={tokenSymbol} onChange={event => setTokenSymbol(event.target.value)} /></label>
                <label className="wide">Initial supply<input defaultValue="1,000,000,000" /></label>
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
              <h2>Tokenomics</h2>
              <div className="splitbar">
                <span style={{ width: `${alloc}%` }}>Creator {alloc}%</span>
                <span style={{ width: `${liq}%` }}>Liquidity {liq}%</span>
                <span style={{ width: `${treasury}%` }}>Treasury {treasury}%</span>
                <span style={{ width: `${100 - alloc - liq - treasury}%` }}>Community</span>
              </div>
              {allocations.map(([name, value, setValue]) => (
                <label className="sliderrow" key={name}>
                  <span>{name}<b>{value}%</b></span>
                  <input type="range" min="0" max="70" value={value} onChange={event => setValue(Number(event.target.value))} />
                </label>
              ))}
              <h2>Trading tax</h2>
              <label className="sliderrow">
                <span>Buy tax <b>{tax}%</b></span>
                <input type="range" min="0" max="10" step="0.5" value={tax} onChange={event => setTax(Number(event.target.value))} />
              </label>
              <div className="notice"><LockKeyhole size={16} aria-hidden="true"/>After graduation, financial parameters can be permanently locked by the project policy.</div>
              <button className="primary full">Continue to Review <ArrowRight size={16} aria-hidden="true"/></button>
            </section>
          </div>
          <aside className="preview">
            <span className="section-kicker">LIVE PREVIEW</span>
            <div className="preview-card">
              <div className="preview-art"><TokenArtwork src={imagePreview ?? tokens[0].image} alt={`${tokenName || 'Token'} token preview`} /></div>
              <h3>{tokenName || 'Token name'}</h3>
              <p>{tokenSymbol || 'SYMBOL'} · Launch preview</p>
              <div className="progress"><span style={{ width: '30%' }} /></div>
              <small>30% launch readiness</small>
            </div>
          </aside>
        </div>
      </main>
    </Shell>
  );
}
