import { defineChain, getAddress, http, isAddress } from 'viem';
import type { Address } from 'viem';
import { createConfig } from 'wagmi';
import { injected } from 'wagmi/connectors';
import { mainnet, sepolia } from 'wagmi/chains';

const configuredChainId = Number(process.env.NEXT_PUBLIC_CHAIN_ID ?? sepolia.id);
const anvilRpcUrl = process.env.NEXT_PUBLIC_RPC_URL || 'http://127.0.0.1:8545';
const sepoliaRpcUrl = process.env.NEXT_PUBLIC_SEPOLIA_RPC_URL || undefined;
const mainnetRpcUrl = process.env.NEXT_PUBLIC_MAINNET_RPC_URL || undefined;
const anvilChain = defineChain({
  id: 31337,
  name: 'Anvil Local',
  nativeCurrency: { name: 'Ether', symbol: 'ETH', decimals: 18 },
  rpcUrls: { default: { http: [anvilRpcUrl] } },
});

export const launchpadChain = configuredChainId === 31337
  ? anvilChain
  : configuredChainId === sepolia.id
    ? sepolia
    : configuredChainId === mainnet.id
      ? mainnet
      : (() => { throw new Error(`Unsupported NEXT_PUBLIC_CHAIN_ID: ${configuredChainId}`); })();

const anvilFirstChains = [anvilChain, sepolia, mainnet] as const;
const sepoliaFirstChains = [sepolia, anvilChain, mainnet] as const;
const mainnetFirstChains = [mainnet, sepolia, anvilChain] as const;
const configuredChains = configuredChainId === 31337
  ? anvilFirstChains
  : configuredChainId === mainnet.id
    ? mainnetFirstChains
    : sepoliaFirstChains;

function readAddress(name: string, value: string | undefined): Address | undefined {
  if (!value) return undefined;
  if (!isAddress(value)) throw new Error(`${name} must be a valid EVM address.`);
  return getAddress(value);
}

export const FACTORY_ADDRESS = readAddress('NEXT_PUBLIC_FACTORY_ADDRESS', process.env.NEXT_PUBLIC_FACTORY_ADDRESS);
export const PAYMENT_TOKEN_ADDRESS = readAddress('NEXT_PUBLIC_PAYMENT_TOKEN_ADDRESS', process.env.NEXT_PUBLIC_PAYMENT_TOKEN_ADDRESS);

export const wagmiConfig = createConfig({
  ssr: true,
  chains: configuredChains,
  connectors: [injected()],
  transports: {
    [mainnet.id]: http(mainnetRpcUrl),
    [sepolia.id]: http(sepoliaRpcUrl),
    [anvilChain.id]: http(anvilRpcUrl),
  },
});

export const factoryAbi = [
  {
    type: 'function', name: 'createProject', stateMutability: 'nonpayable',
    inputs: [{
      name: 'config', type: 'tuple', components: [
        {name:'tokenName',type:'string'},
        {name:'tokenSymbol',type:'string'},
        {name:'initialTokenSupply',type:'uint256'},
        {name:'initialPaymentLiquidity',type:'uint256'},
        {name:'graduationTarget',type:'uint256'},
        {name:'treasury',type:'address'},
        {name:'liquidityReceiver',type:'address'},
        {name:'liquidityManager',type:'address'},
        {name:'buyTaxBps',type:'uint256'},
        {name:'sellTaxBps',type:'uint256'},
        {name:'creatorShareBps',type:'uint256'},
        {name:'treasuryShareBps',type:'uint256'},
        {name:'liquidityShareBps',type:'uint256'},
        {name:'burnShareBps',type:'uint256'},
        {name:'imageURI',type:'string'},
      ]
    }],
    outputs: [
      {name:'projectId',type:'uint256'},
      {name:'tokenAddress',type:'address'},
      {name:'curveAddress',type:'address'}
    ],
  },
  {
    type:'function', name:'initializeProject', stateMutability:'nonpayable',
    inputs:[{name:'projectId',type:'uint256'}], outputs:[]
  },
  {
    type:'function', name:'paymentToken', stateMutability:'view',
    inputs:[], outputs:[{name:'',type:'address'}]
  },
  {
    type:'function', name:'projectCount', stateMutability:'view',
    inputs:[], outputs:[{name:'',type:'uint256'}]
  },
  {
    type:'event', name:'ProjectCreated',
    inputs:[
      {indexed:true,name:'projectId',type:'uint256'},
      {indexed:true,name:'creator',type:'address'},
      {indexed:true,name:'token',type:'address'},
      {indexed:false,name:'bondingCurve',type:'address'},
      {indexed:false,name:'treasury',type:'address'},
      {indexed:false,name:'liquidityReceiver',type:'address'},
      {indexed:false,name:'liquidityManager',type:'address'},
      {indexed:false,name:'initialTokenSupply',type:'uint256'},
      {indexed:false,name:'initialPaymentLiquidity',type:'uint256'},
      {indexed:false,name:'graduationTarget',type:'uint256'},
      {indexed:false,name:'imageURI',type:'string'},
    ]
  },
  {
    type:'event', name:'ProjectInitialized',
    inputs:[
      {indexed:true,name:'projectId',type:'uint256'},
      {indexed:true,name:'creator',type:'address'},
      {indexed:true,name:'bondingCurve',type:'address'},
      {indexed:false,name:'tokenAmount',type:'uint256'},
      {indexed:false,name:'paymentAmount',type:'uint256'},
    ]
  },
] as const;

export const erc20Abi = [
  {type:'function',name:'approve',stateMutability:'nonpayable',inputs:[{name:'spender',type:'address'},{name:'amount',type:'uint256'}],outputs:[{name:'',type:'bool'}]},
  {type:'function',name:'allowance',stateMutability:'view',inputs:[{name:'owner',type:'address'},{name:'spender',type:'address'}],outputs:[{name:'',type:'uint256'}]},
  {type:'function',name:'balanceOf',stateMutability:'view',inputs:[{name:'account',type:'address'}],outputs:[{name:'',type:'uint256'}]},
  {type:'function',name:'decimals',stateMutability:'view',inputs:[],outputs:[{name:'',type:'uint8'}]},
  {type:'function',name:'name',stateMutability:'view',inputs:[],outputs:[{name:'',type:'string'}]},
  {type:'function',name:'symbol',stateMutability:'view',inputs:[],outputs:[{name:'',type:'string'}]},
] as const;

export const launchTokenAbi = [
  ...erc20Abi,
  {type:'function',name:'imageURI',stateMutability:'view',inputs:[],outputs:[{name:'',type:'string'}]},
  {type:'function',name:'creator',stateMutability:'view',inputs:[],outputs:[{name:'',type:'address'}]},
  {type:'function',name:'buyTaxBps',stateMutability:'view',inputs:[],outputs:[{name:'',type:'uint256'}]},
  {type:'function',name:'sellTaxBps',stateMutability:'view',inputs:[],outputs:[{name:'',type:'uint256'}]},
] as const;

export const curveAbi = [
  {type:'function',name:'buy',stateMutability:'nonpayable',inputs:[{name:'paymentAmount',type:'uint256'},{name:'minimumTokenAmount',type:'uint256'}],outputs:[{name:'tokenAmountReceived',type:'uint256'}]},
  {type:'function',name:'sell',stateMutability:'nonpayable',inputs:[{name:'grossTokenAmount',type:'uint256'},{name:'minimumPaymentAmount',type:'uint256'}],outputs:[{name:'paymentAmount',type:'uint256'}]},
  {type:'function',name:'getAmountOutBuy',stateMutability:'view',inputs:[{name:'paymentAmount',type:'uint256'}],outputs:[{name:'tokenAmountReceived',type:'uint256'}]},
  {type:'function',name:'getAmountOutSell',stateMutability:'view',inputs:[{name:'grossTokenAmount',type:'uint256'}],outputs:[{name:'paymentAmount',type:'uint256'}]},
  {type:'function',name:'paymentTokenReserve',stateMutability:'view',inputs:[],outputs:[{name:'',type:'uint256'}]},
  {type:'function',name:'saleTokenReserve',stateMutability:'view',inputs:[],outputs:[{name:'',type:'uint256'}]},
  {type:'function',name:'graduationTarget',stateMutability:'view',inputs:[],outputs:[{name:'',type:'uint256'}]},
  {type:'function',name:'graduated',stateMutability:'view',inputs:[],outputs:[{name:'',type:'bool'}]},
  {type:'event',name:'Bought',inputs:[
    {indexed:true,name:'buyer',type:'address'},{indexed:false,name:'paymentAmount',type:'uint256'},
    {indexed:false,name:'grossTokenAmount',type:'uint256'},{indexed:false,name:'tokenTaxAmount',type:'uint256'},
    {indexed:false,name:'tokenAmountReceived',type:'uint256'},{indexed:false,name:'feeAmount',type:'uint256'}
  ]},
  {type:'event',name:'Sold',inputs:[
    {indexed:true,name:'seller',type:'address'},{indexed:false,name:'grossTokenAmount',type:'uint256'},
    {indexed:false,name:'netTokenAmount',type:'uint256'},{indexed:false,name:'paymentAmount',type:'uint256'},
    {indexed:false,name:'feeAmount',type:'uint256'}
  ]},
  {type:'event',name:'Graduated',inputs:[
    {indexed:false,name:'saleTokenReserve',type:'uint256'},{indexed:false,name:'paymentTokenReserve',type:'uint256'}
  ]},
] as const;
