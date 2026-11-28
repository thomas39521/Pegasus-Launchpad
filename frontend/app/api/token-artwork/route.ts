import { NextResponse } from 'next/server';

const MAX_IMAGE_SIZE = 2 * 1024 * 1024;
const ACCEPTED_IMAGE_TYPES = ['image/png', 'image/jpeg', 'image/webp'];

export const runtime = 'nodejs';

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null;
}

export async function POST() {
  const pinataJwt = process.env.PINATA_JWT;
  if (!pinataJwt) {
    return NextResponse.json(
      { error: 'IPFS uploads are not configured. Add PINATA_JWT to frontend/.env.local.' },
      { status: 503 },
    );
  }

  let pinataResponse: Response;
  try {
    pinataResponse = await fetch('https://uploads.pinata.cloud/v3/files/sign', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${pinataJwt}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        network: 'public',
        date: Math.floor(Date.now() / 1000),
        expires: 60,
        max_file_size: MAX_IMAGE_SIZE,
        allow_mime_types: ACCEPTED_IMAGE_TYPES,
      }),
      cache: 'no-store',
    });
  } catch {
    return NextResponse.json({ error: 'Could not connect to the IPFS upload provider.' }, { status: 502 });
  }

  if (!pinataResponse.ok) {
    return NextResponse.json(
      { error: `The IPFS provider rejected the upload request (HTTP ${pinataResponse.status}). Check the server-side Pinata configuration.` },
      { status: 502 },
    );
  }

  let providerPayload: unknown;
  try {
    providerPayload = await pinataResponse.json();
  } catch {
    return NextResponse.json({ error: 'The IPFS provider returned an invalid response.' }, { status: 502 });
  }

  const uploadURL = isRecord(providerPayload) && typeof providerPayload.data === 'string'
    ? providerPayload.data
    : null;
  if (!uploadURL || !uploadURL.startsWith('https://')) {
    return NextResponse.json({ error: 'The IPFS provider did not return a valid temporary upload URL.' }, { status: 502 });
  }

  return NextResponse.json(
    { uploadURL },
    { headers: { 'Cache-Control': 'no-store' } },
  );
}
