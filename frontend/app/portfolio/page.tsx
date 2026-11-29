'use client';

import Link from 'next/link';
import { useEffect, useState } from 'react';
import { getAddress } from 'viem';
import { useAccount, usePublicClient } from 'wagmi';
import Shell from '../../components/Shell';
import TokenArtwork from '../../components/TokenArtwork';
import { fetchAllProjects } from '../../lib/api';
import { formatTokenAmount } from '../../lib/format';
import { curveAbi, erc20Abi, launchTokenAbi, launchpadChain, PAYMENT_TOKEN_ADDRESS } from '../../lib/contracts';
import type { LaunchToken } from '../../lib/tokens';

type Holding = {
  token: LaunchToken;
  balance: bigint;
  tokenDecimals: number;
  sellValue: bigint | null;
};

type PaymentAsset = {
  decimals: number;
  symbol: string;
};

export default function Portfolio() {
  const { address, chainId } = useAccount();
  const publicClient = usePublicClient({ chainId: launchpadChain.id });
  const [holdings, setHoldings] = useState<Holding[]>([]);
  const [paymentAsset, setPaymentAsset] = useState<PaymentAsset | null>(null);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const wrongNetwork = Boolean(address && chainId !== launchpadChain.id);

  useEffect(() => {
    if (!address || wrongNetwork) {
      setHoldings([]);
      setPaymentAsset(null);
      setError('');
      setLoading(false);
      return;
    }
    if (!publicClient) {
      setError(`The ${launchpadChain.name} RPC client is unavailable.`);
      setLoading(false);
      return;
    }

    const controller = new AbortController();
    setHoldings([]);
    setPaymentAsset(null);
    setError('');
    setLoading(true);

    void (async () => {
      try {
        if (!PAYMENT_TOKEN_ADDRESS) throw new Error('The payment token address is not configured.');

        const [projects, paymentDecimals, paymentSymbol] = await Promise.all([
          fetchAllProjects(controller.signal),
          publicClient.readContract({ address: PAYMENT_TOKEN_ADDRESS, abi: erc20Abi, functionName: 'decimals' }),
          publicClient.readContract({ address: PAYMENT_TOKEN_ADDRESS, abi: erc20Abi, functionName: 'symbol' }),
        ]);
        if (controller.signal.aborted) return;
        setPaymentAsset({ decimals: paymentDecimals, symbol: paymentSymbol });

        const balances = await Promise.all(projects.map(async token => {
          if (!token.address) throw new Error(`The indexed ${token.symbol} project has no token address.`);
          const tokenAddress = getAddress(token.address);
          const [balance, tokenDecimals] = await Promise.all([
            publicClient.readContract({ address: tokenAddress, abi: launchTokenAbi, functionName: 'balanceOf', args: [address] }),
            publicClient.readContract({ address: tokenAddress, abi: launchTokenAbi, functionName: 'decimals' }),
          ]);
          return balance === 0n ? null : { token, balance, tokenDecimals };
        }));
        const nonzeroBalances = balances.filter((holding): holding is NonNullable<typeof holding> => holding !== null);
        const pricedHoldings = await Promise.all(nonzeroBalances.map(async holding => {
          if (holding.token.badge !== 'Live' || !holding.token.curveAddress) {
            return { ...holding, sellValue: null };
          }
          try {
            const sellValue = await publicClient.readContract({
              address: getAddress(holding.token.curveAddress),
              abi: curveAbi,
              functionName: 'getAmountOutSell',
              args: [holding.balance],
            });
            return { ...holding, sellValue };
          } catch {
            return { ...holding, sellValue: null };
          }
        }));
        if (controller.signal.aborted) return;
        setHoldings(pricedHoldings);
      } catch (cause) {
        if (!controller.signal.aborted) {
          setError(cause instanceof Error ? cause.message : 'Unable to load wallet holdings.');
        }
      } finally {
        if (!controller.signal.aborted) setLoading(false);
      }
    })();

    return () => controller.abort();
  }, [address, publicClient, wrongNetwork]);

  const allHoldingsPriced = holdings.every(holding => holding.sellValue !== null);
  const totalSellValue = holdings.reduce((total, holding) => total + (holding.sellValue ?? 0n), 0n);
  const livePositions = holdings.filter(holding => holding.token.badge === 'Live').length;

  return (
    <Shell>
      <main className="subpage">
        <div className="subhero compact">
          <span className="section-kicker">YOUR ON-CHAIN POSITION</span>
          <h1>My <span>Portfolio</span></h1>
          <p>Token balances and estimated sell quotes for this launchpad.</p>
        </div>
        {!address ? (
          <section className="tablecard">
            <h2>Connect your wallet</h2>
            <p className="muted">Use Connect Wallet in the header to view your launchpad token balances.</p>
          </section>
        ) : wrongNetwork ? (
          <section className="tablecard">
            <h2>Switch network</h2>
            <p className="muted">Switch your wallet to {launchpadChain.name} to view balances on this launchpad.</p>
          </section>
        ) : error ? (
          <p className="wallet-error" role="alert">{error}</p>
        ) : loading ? (
          <p className="project-state" role="status">Reading on-chain token balances…</p>
        ) : (
          <>
            <div className="portfolio-grid">
              <div className="balance">
                <span>Estimated sell value</span>
                <b>{paymentAsset && allHoldingsPriced ? `${formatTokenAmount(totalSellValue, paymentAsset.decimals)} ${paymentAsset.symbol}` : '—'}</b>
                <small>Based on current bonding-curve quotes</small>
              </div>
              <div className="balance">
                <span>Token holdings</span>
                <b>{holdings.length}</b>
                <small>Indexed launchpad tokens in this wallet</small>
              </div>
              <div className="balance">
                <span>Live positions</span>
                <b>{livePositions}</b>
                <small>Holdings with an active curve</small>
              </div>
            </div>
            <section className="tablecard">
              <h2>Holdings</h2>
              {holdings.length === 0 ? (
                <p className="muted">No launchpad tokens were found for this wallet on {launchpadChain.name}.</p>
              ) : holdings.map(holding => (
                <Link className="holding holding-link" key={holding.token.address} href={`/token/${holding.token.symbol.toLowerCase()}`}>
                  <TokenArtwork src={holding.token.image} alt={`${holding.token.name} token artwork`} className="token-artwork--avatar" />
                  <div>
                    <b>{holding.token.symbol} · {holding.token.name}</b>
                    <span>{formatTokenAmount(holding.balance, holding.tokenDecimals)} tokens</span>
                  </div>
                  <strong>
                    {holding.sellValue !== null && paymentAsset
                      ? `${formatTokenAmount(holding.sellValue, paymentAsset.decimals)} ${paymentAsset.symbol}`
                      : 'Quote unavailable'}
                  </strong>
                </Link>
              ))}
              {holdings.some(holding => holding.sellValue === null) && (
                <p className="notice">Some holdings do not have a current sell quote; their balances are still shown.</p>
              )}
            </section>
          </>
        )}
      </main>
    </Shell>
  );
}
