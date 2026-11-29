import { NextResponse } from 'next/server';

const MAX_IMAGE_SIZE = 5 * 1024 * 1024;
const ACCEPTED_IMAGE_TYPES = ['image/png', 'image/jpeg', 'image/webp'];

export const runtime = 'nodejs';

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null;
}

export async function POST(request: Request) {
  const pinataJwt = process.env.PINATA_JWT?.trim();
  if (!pinataJwt) {
    return NextResponse.json(
      { error: 'IPFS uploads are not configured. Set PINATA_JWT as a server-only environment variable.' },
      { status: 503 },
    );
  }
  if (!/^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/.test(pinataJwt)) {
    return NextResponse.json(
      { error: 'PINATA_JWT must be a raw JWT with three URL-safe segments and no spaces or Bearer prefix.' },
      { status: 503 },
    );
  }

  const contentLength = Number(request.headers.get('content-length'));
  if (Number.isFinite(contentLength) && contentLength > MAX_IMAGE_SIZE + 64 * 1024) {
    return NextResponse.json({ error: 'The image must be 5 MB or smaller.' }, { status: 413 });
  }

  let requestData: FormData;
  try {
    requestData = await request.formData();
  } catch {
    return NextResponse.json({ error: 'The image upload request is invalid.' }, { status: 400 });
  }

  const file = requestData.get('file');
  if (!(file instanceof File)) {
    return NextResponse.json({ error: 'Choose an image to upload.' }, { status: 400 });
  }
  if (!ACCEPTED_IMAGE_TYPES.includes(file.type)) {
    return NextResponse.json({ error: 'Choose a PNG, JPG, or WebP image.' }, { status: 400 });
  }
  if (file.size > MAX_IMAGE_SIZE) {
    return NextResponse.json({ error: 'The image must be 5 MB or smaller.' }, { status: 413 });
  }

  const pinataForm = new FormData();
  pinataForm.set('file', file, file.name);
  pinataForm.set('network', 'public');

  let pinataResponse: Response;
  try {
    pinataResponse = await fetch('https://uploads.pinata.cloud/v3/files', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${pinataJwt}`,
      },
      body: pinataForm,
      cache: 'no-store',
    });
  } catch {
    return NextResponse.json(
      { error: 'Could not reach Pinata V3. Check network access to uploads.pinata.cloud.' },
      { status: 502 },
    );
  }

  if (!pinataResponse.ok) {
    return NextResponse.json(
      { error: `Pinata rejected the upload (HTTP ${pinataResponse.status}). Check that the JWT has org:files:write permission.` },
      { status: 502 },
    );
  }

  let providerPayload: unknown;
  try {
    providerPayload = await pinataResponse.json();
  } catch {
    return NextResponse.json({ error: 'The IPFS provider returned an invalid response.' }, { status: 502 });
  }

  const cid = isRecord(providerPayload) && isRecord(providerPayload.data)
    ? providerPayload.data.cid
    : null;
  if (typeof cid !== 'string' || !/^[a-zA-Z0-9]+$/.test(cid)) {
    return NextResponse.json({ error: 'Pinata did not return a valid content identifier.' }, { status: 502 });
  }

  return NextResponse.json(
    { cid, imageURI: `ipfs://${cid}` },
    { headers: { 'Cache-Control': 'no-store' } },
  );
}
