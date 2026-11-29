'use client';

import Link from 'next/link';
import { useEffect, useState } from 'react';
import { usePublicClient } from 'wagmi';
import Shell from '../../components/Shell';
import TokenArtwork from '../../components/TokenArtwork';
import { fetchLeaderboard, type LeaderboardEntry } from '../../lib/api';
import { formatTokenAmount } from '../../lib/format';
import { erc20Abi, launchpadChain, PAYMENT_TOKEN_ADDRESS } from '../../lib/contracts';

type PaymentAsset = {
  decimals: number;
  symbol: string;
};

export default function Leaderboard() {
  const publicClient = usePublicClient({ chainId: launchpadChain.id });
  const [entries, setEntries] = useState<LeaderboardEntry[]>([]);
  const [total, setTotal] = useState(0);
  const [paymentAsset, setPaymentAsset] = useState<PaymentAsset | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [paymentError, setPaymentError] = useState('');

  useEffect(() => {
    const controller = new AbortController();
    setLoading(true);
    setError('');
    setPaymentError('');
    setPaymentAsset(null);

    void (async () => {
      try {
        const result = await fetchLeaderboard({ limit: 20, signal: controller.signal });
        if (controller.signal.aborted) return;
        setEntries(result.items);
        setTotal(result.total);

        if (!PAYMENT_TOKEN_ADDRESS || !publicClient) {
          setPaymentError('Payment token information is unavailable; trading volume cannot be formatted.');
          return;
        }
        try {
          const [decimals, symbol] = await Promise.all([
            publicClient.readContract({ address: PAYMENT_TOKEN_ADDRESS, abi: erc20Abi, functionName: 'decimals' }),
            publicClient.readContract({ address: PAYMENT_TOKEN_ADDRESS, abi: erc20Abi, functionName: 'symbol' }),
          ]);
          if (!controller.signal.aborted) setPaymentAsset({ decimals, symbol });
        } catch {
          if (!controller.signal.aborted) {
            setPaymentError('Could not read payment-token metadata; trading volume cannot be formatted.');
          }
        }
      } catch (cause) {
        if (!controller.signal.aborted) {
          setError(cause instanceof Error ? cause.message : 'Unable to load the leaderboard.');
        }
      } finally {
        if (!controller.signal.aborted) setLoading(false);
      }
    })();

    return () => controller.abort();
  }, [publicClient]);

  return (
    <Shell>
      <main className="subpage">
        <div className="subhero compact">
          <span className="section-kicker">THE MARKET PULSE</span>
          <h1>Top <span>Launches</span></h1>
          <p>Ranked by indexed lifetime trading volume on {launchpadChain.name}.</p>
        </div>
        {loading ? (
          <p className="project-state" role="status">Loading indexed trading activity…</p>
        ) : error ? (
          <p className="wallet-error" role="alert">{error}</p>
        ) : entries.length === 0 ? (
          <section className="tablecard"><p className="muted">No indexed launches yet.</p></section>
        ) : (
          <section className="leaderboard">
            {entries.map((entry, index) => (
              <div className="rank" key={entry.projectId}>
                <b>#{index + 1}</b>
                <TokenArtwork src={entry.image} alt={`${entry.name} token artwork`} className="token-artwork--avatar" />
                <div><strong>{entry.name}</strong><span>{entry.badge} · {entry.tradeCount} trades</span></div>
                <em>
                  {paymentAsset
                    ? `${formatTokenAmount(BigInt(entry.volume), paymentAsset.decimals)} ${paymentAsset.symbol}`
                    : 'Volume unavailable'}
                </em>
                <strong className="gain">{entry.progress}%</strong>
                <Link className="view" href={`/token/${entry.symbol.toLowerCase()}`}>View</Link>
              </div>
            ))}
            {paymentError && <p className="notice">{paymentError}</p>}
            <p className="muted">Showing {entries.length} of {total} indexed launches. The final column is initial liquidity progress.</p>
          </section>
        )}
      </main>
    </Shell>
  );
}
