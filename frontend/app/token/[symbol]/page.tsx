'use client';

import Link from 'next/link';
import { useParams } from 'next/navigation';
import { useEffect, useState } from 'react';
import { Activity, ArrowLeft, ArrowRight, Sparkles } from 'lucide-react';
import { getAddress, parseUnits } from 'viem';
import { useAccount, usePublicClient, useWriteContract } from 'wagmi';
import Shell from '../../../components/Shell';
import TokenArtwork from '../../../components/TokenArtwork';
import { fetchProject } from '../../../lib/api';
import { formatTokenAmount } from '../../../lib/format';
import { curveAbi, erc20Abi, launchTokenAbi, launchpadChain, PAYMENT_TOKEN_ADDRESS } from '../../../lib/contracts';
import type { LaunchToken } from '../../../lib/tokens';

type TradeSide = 'buy' | 'sell';
type CurvePoint = { input: bigint; output: bigint };

function getCurvePolyline(points: CurvePoint[]): string {
  if (points.length < 2) return '';
  const maxInput = points.reduce((max, point) => point.input > max ? point.input : max, 0n);
  const maxOutput = points.reduce((max, point) => point.output > max ? point.output : max, 0n);
  if (maxInput === 0n || maxOutput === 0n) return '';

  return points.map(point => {
    const x = 42 + Number((point.input * 560n) / maxInput);
    const y = 228 - Number((point.output * 188n) / maxOutput);
    return `${x},${y}`;
  }).join(' ');
}

export default function TokenPage() {
  const { symbol } = useParams<{ symbol: string }>();
  const [token, setToken] = useState<LaunchToken | null>(null);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');
  const [side, setSide] = useState<TradeSide>('buy');
  const [amount, setAmount] = useState('100');
  const [quote, setQuote] = useState('');
  const [quoteAmount, setQuoteAmount] = useState<bigint | null>(null);
  const [quoteError, setQuoteError] = useState('');
  const [curvePoints, setCurvePoints] = useState<CurvePoint[]>([]);
  const [curveError, setCurveError] = useState('');
  const [isLoadingCurve, setIsLoadingCurve] = useState(false);
  const [paymentSymbol, setPaymentSymbol] = useState('payment token');
  const [tradeStatus, setTradeStatus] = useState('');
  const [tradeError, setTradeError] = useState('');
  const [isQuoting, setIsQuoting] = useState(false);
  const { address, chainId } = useAccount();
  const publicClient = usePublicClient({ chainId: launchpadChain.id });
  const { writeContractAsync, isPending: walletIsPending } = useWriteContract();

  useEffect(() => {
    const controller = new AbortController();
    setLoading(true);
    setLoadError('');
    void fetchProject(String(symbol), controller.signal)
      .then(setToken)
      .catch(error => {
        if (!controller.signal.aborted) {
          setLoadError(error instanceof Error ? error.message : 'Unable to load this project.');
        }
      })
      .finally(() => {
        if (!controller.signal.aborted) setLoading(false);
      });
    return () => controller.abort();
  }, [symbol]);

  useEffect(() => {
    if (!token?.curveAddress || !token.address || !PAYMENT_TOKEN_ADDRESS || !publicClient || !amount.trim()) {
      setQuote('');
      setQuoteAmount(null);
      setQuoteError('');
      setIsQuoting(false);
      return;
    }
    if (token.badge !== 'Live') {
      setQuote('');
      setQuoteAmount(null);
      setQuoteError('This project has not been initialized for trading yet.');
      setIsQuoting(false);
      return;
    }

    const curveAddress = getAddress(token.curveAddress);
    const tokenAddress = getAddress(token.address);
    const paymentTokenAddress = PAYMENT_TOKEN_ADDRESS;
    const controller = new AbortController();
    setQuote('');
    setQuoteAmount(null);
    setQuoteError('');
    setIsQuoting(true);
    const timer = window.setTimeout(() => {
      void (async () => {
        try {
          const [paymentDecimals, tokenDecimals, nextPaymentSymbol] = await Promise.all([
            publicClient.readContract({ address: paymentTokenAddress, abi: erc20Abi, functionName: 'decimals' }),
            publicClient.readContract({ address: tokenAddress, abi: launchTokenAbi, functionName: 'decimals' }),
            publicClient.readContract({ address: paymentTokenAddress, abi: erc20Abi, functionName: 'symbol' }),
          ]);
          const inputAmount = parseUnits(amount, side === 'buy' ? paymentDecimals : tokenDecimals);
          const output = await publicClient.readContract({
            address: curveAddress,
            abi: curveAbi,
            functionName: side === 'buy' ? 'getAmountOutBuy' : 'getAmountOutSell',
            args: [inputAmount],
          });
          if (controller.signal.aborted) return;
          setPaymentSymbol(nextPaymentSymbol);
          setQuoteAmount(output);
          setQuote(`${formatTokenAmount(output, side === 'buy' ? tokenDecimals : paymentDecimals)} ${side === 'buy' ? token.symbol : nextPaymentSymbol}`);
        } catch (error) {
          if (!controller.signal.aborted) {
            setQuote('');
            setQuoteAmount(null);
            setQuoteError(error instanceof Error ? error.message : 'Unable to quote this trade.');
          }
        } finally {
          if (!controller.signal.aborted) setIsQuoting(false);
        }
      })();
    }, 250);

    return () => {
      window.clearTimeout(timer);
      controller.abort();
    };
  }, [amount, publicClient, side, token]);

  useEffect(() => {
    if (!token?.curveAddress || token.badge !== 'Live' || !publicClient) {
      setCurvePoints([]);
      setCurveError('');
      setIsLoadingCurve(false);
      return;
    }

    const controller = new AbortController();
    const curveAddress = getAddress(token.curveAddress);
    setCurvePoints([]);
    setCurveError('');
    setIsLoadingCurve(true);

    void (async () => {
      try {
        const reserve = await publicClient.readContract({
          address: curveAddress,
          abi: curveAbi,
          functionName: side === 'buy' ? 'paymentTokenReserve' : 'saleTokenReserve',
        });
        const ratios = [1000n, 2500n, 5000n, 7500n, 10000n, 12500n, 15000n, 17500n, 20000n];
        const inputs = ratios.map(ratio => (reserve * ratio) / 10000n).filter(input => input > 0n);
        if (inputs.length < 2) throw new Error('The curve reserve is too small to draw a quote curve.');

        const outputs = await Promise.all(inputs.map(input => publicClient.readContract({
          address: curveAddress,
          abi: curveAbi,
          functionName: side === 'buy' ? 'getAmountOutBuy' : 'getAmountOutSell',
          args: [input],
        })));
        if (!controller.signal.aborted) {
          setCurvePoints(inputs.map((input, index) => ({ input, output: outputs[index] })));
        }
      } catch (error) {
        if (!controller.signal.aborted) {
          setCurveError(error instanceof Error ? error.message : 'Unable to load curve samples.');
        }
      } finally {
        if (!controller.signal.aborted) setIsLoadingCurve(false);
      }
    })();

    return () => controller.abort();
  }, [publicClient, side, token]);

  async function submitTrade() {
    setTradeError('');
    setTradeStatus('');
    try {
      if (!token?.curveAddress || !token.address) throw new Error('This project is missing its on-chain token or curve address.');
      if (!address) throw new Error('Connect a wallet before trading.');
      if (chainId !== launchpadChain.id) throw new Error(`Switch your wallet to ${launchpadChain.name}.`);
      if (!publicClient || !PAYMENT_TOKEN_ADDRESS) throw new Error('The chain client or payment token is not configured.');
      if (!quoteAmount || !amount.trim()) throw new Error('Enter a valid amount and wait for a trade quote.');

      const curveAddress = getAddress(token.curveAddress);
      const tokenAddress = getAddress(token.address);
      const inputDecimals = side === 'buy'
        ? await publicClient.readContract({ address: PAYMENT_TOKEN_ADDRESS, abi: erc20Abi, functionName: 'decimals' })
        : await publicClient.readContract({ address: tokenAddress, abi: launchTokenAbi, functionName: 'decimals' });
      const inputAmount = parseUnits(amount, inputDecimals);
      const minimumOutput = (quoteAmount * 9950n) / 10000n;
      const approvalToken = side === 'buy' ? PAYMENT_TOKEN_ADDRESS : tokenAddress;

      setTradeStatus(`Approve ${side === 'buy' ? 'payment token' : token.symbol} in your wallet…`);
      const approvalHash = await writeContractAsync({
        address: approvalToken,
        abi: erc20Abi,
        functionName: 'approve',
        args: [curveAddress, inputAmount],
        chainId: launchpadChain.id,
      });
      const approvalReceipt = await publicClient.waitForTransactionReceipt({ hash: approvalHash });
      if (approvalReceipt.status !== 'success') throw new Error('Token approval transaction reverted.');

      setTradeStatus(`Confirm ${side} transaction in your wallet…`);
      const tradeHash = await writeContractAsync({
        address: curveAddress,
        abi: curveAbi,
        functionName: side,
        args: side === 'buy'
          ? [inputAmount, minimumOutput]
          : [inputAmount, minimumOutput],
        chainId: launchpadChain.id,
      });
      const tradeReceipt = await publicClient.waitForTransactionReceipt({ hash: tradeHash });
      if (tradeReceipt.status !== 'success') throw new Error('Trade transaction reverted.');
      setTradeStatus(`Trade confirmed: ${tradeHash}`);
    } catch (error) {
      setTradeStatus('');
      setTradeError(error instanceof Error ? error.message : 'The trade failed.');
    }
  }

  if (loading) return <Shell><main className="tokenpage"><p className="project-state" role="status">Loading indexed project…</p></main></Shell>;
  if (loadError || !token) return <Shell><main className="tokenpage"><p className="project-state error" role="alert">{loadError || 'Project not found.'}</p><Link className="secondary" href="/explore"><ArrowLeft size={16}/>Back to Explore</Link></main></Shell>;

  const isLive = token.badge === 'Live';
  const curvePolyline = getCurvePolyline(curvePoints);
  const curveCoordinates = curvePolyline ? curvePolyline.split(' ') : [];
  return (
    <Shell>
      <main className="tokenpage">
        <section className="tokenhero">
          <div className="tokenhero-art"><TokenArtwork src={token.image} alt={`${token.name} token artwork`}/></div>
          <div className="tokenhero-copy">
            <span className={`badge ${token.tone}`}><Sparkles size={13} aria-hidden="true"/>{token.badge}</span>
            <h1>{token.name} <span>{token.symbol}</span></h1>
            <p className="muted">Project #{token.address ? token.address.slice(2, 8) : '—'} · Bonding-curve launch</p>
            <div className="bigprice">{token.price} <b>{token.change}</b></div>
            <div className="progress-head"><span>Graduation progress</span><b>{token.progress}%</b></div>
            <div className="progress"><span style={{ width: `${token.progress}%` }}/></div>
            <p className="muted">{token.raised} / {token.target} initial liquidity / graduation target</p>
            <div className="metrics big">
              <div><b>{token.market}</b><span>Market Cap</span></div>
              <div><b>{token.volume}</b><span>24h Volume</span></div>
              <div><b>{token.holders}</b><span>Holders</span></div>
            </div>
            <Link className="secondary" href="/explore"><ArrowLeft size={16} aria-hidden="true"/>Back to Explore</Link>
          </div>
        </section>
        <section className="trade">
          <div className="tablecard">
            <h2>Live curve quote</h2>
            <p className="muted">Token: {token.address}</p>
            <p className="muted">Bonding curve: {token.curveAddress}</p>
            <div className="curve-chart-panel">
              <div className="curve-chart-heading">
                <Activity size={20} aria-hidden="true"/>
                <div>
                  <strong>{side === 'buy' ? 'Buy' : 'Sell'} quote curve</strong>
                  <span>Sampled from current on-chain reserves · not historical price data</span>
                </div>
              </div>
              {curveError ? (
                <p className="wallet-error" role="alert">{curveError}</p>
              ) : curvePoints.length ? (
                <svg className="curve-chart" viewBox="0 0 640 260" role="img" aria-label={`${side} curve quote sampled from the bonding curve`}>
                  <path d="M42 20V228H620" fill="none" stroke="rgba(190,165,255,.35)" strokeWidth="1"/>
                  <path d="M42 74H620M42 126H620M42 178H620" fill="none" stroke="rgba(190,165,255,.12)" strokeWidth="1"/>
                  <polyline points={curvePolyline} fill="none" stroke="#b77cff" strokeWidth="4" strokeLinecap="round" strokeLinejoin="round"/>
                  {curveCoordinates.map((coordinates, index) => {
                    const [cx, cy] = coordinates.split(',');
                    const point = curvePoints[index];
                    return <circle key={point.input.toString()} cx={cx} cy={cy} r="4" fill="#e1c4ff"/>;
                  })}
                </svg>
              ) : (
                <p className="project-state" role="status">{isLoadingCurve ? 'Reading curve samples on-chain…' : 'Curve samples are not available.'}</p>
              )}
              <div className="curve-chart-axis">
                <span>Input: {side === 'buy' ? paymentSymbol : token.symbol}</span>
                <span>Output: {side === 'buy' ? token.symbol : paymentSymbol}</span>
              </div>
              {quote && <p className="curve-current-quote">{amount} {side === 'buy' ? paymentSymbol : token.symbol} → {quote}</p>}
            </div>
          </div>
          <div className="tradebox">
            <div className="tabs">
              <button className={side === 'buy' ? 'active' : ''} onClick={() => { setSide('buy'); setAmount('100'); }}>Buy</button>
              <button className={side === 'sell' ? 'active' : ''} onClick={() => { setSide('sell'); setAmount('1'); }}>Sell</button>
            </div>
            <label>{side === 'buy' ? 'You pay (payment token)' : `You sell (${token.symbol})`}
              <input inputMode="decimal" value={amount} onChange={event => setAmount(event.target.value)} />
            </label>
            <label>Estimated receive
              <input readOnly value={isQuoting ? 'Quoting…' : quote || '—'} />
            </label>
            {quoteError && <p className="wallet-error" role="alert">{quoteError}</p>}
            {quoteAmount === 0n && <p className="notice">This amount rounds to zero output. Increase it to get a tradable quote.</p>}
            {!isLive && <p className="notice">This project has not been initialized for trading yet.</p>}
            {tradeStatus && <p className="upload-status uploaded" role="status">{tradeStatus}</p>}
            {tradeError && <p className="wallet-error" role="alert">{tradeError}</p>}
            <div className="fees"><span>Slippage tolerance</span><b>0.50%</b></div>
            <button className="primary full" onClick={() => void submitTrade()} disabled={!isLive || walletIsPending || isQuoting || !quoteAmount}>
              {walletIsPending ? 'Confirm in wallet…' : `${side === 'buy' ? 'Approve & buy' : 'Approve & sell'} ${token.symbol}`} <ArrowRight size={16} aria-hidden="true"/>
            </button>
          </div>
        </section>
      </main>
    </Shell>
  );
}
