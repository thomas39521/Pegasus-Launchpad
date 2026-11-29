export type GuideSection = {
  heading: string;
  paragraphs: string[];
  bullets?: string[];
  code?: string;
  callout?: string;
};

export type Guide = {
  slug: string;
  title: string;
  summary: string;
  status: string;
  sections: GuideSection[];
};

export const guides: Guide[] = [
  {
    slug: 'getting-started',
    title: 'Getting Started',
    summary: 'Run the app against Anvil and connect the frontend, API, and indexer.',
    status: 'Local development',
    sections: [
      {
        heading: 'What you need',
        paragraphs: ['Use Node.js 20 or newer, npm, Foundry, a local Anvil node, and a development PostgreSQL database for the backend indexer. Keep all private keys and provider credentials in local environment files.'],
        bullets: ['The frontend defaults to Sepolia unless NEXT_PUBLIC_CHAIN_ID is set to 31337.', 'The RPC, factory, and payment-token addresses must all belong to the same chain.', 'The connected wallet needs test ETH for gas and the configured payment token for initial liquidity.'],
      },
      {
        heading: 'Configure and start the app',
        paragraphs: ['Start Anvil or use your existing local node, then set the frontend values in frontend/.env.local. Configure the API and indexer with the variables listed in backend/README.md, including the same chain ID, RPC URL, and factory address.'],
        code: 'NEXT_PUBLIC_CHAIN_ID=31337\nNEXT_PUBLIC_RPC_URL=http://127.0.0.1:8545\nNEXT_PUBLIC_FACTORY_ADDRESS=0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512\nNEXT_PUBLIC_PAYMENT_TOKEN_ADDRESS=0x5FbDB2315678afecb367f032d93F642f64180aa3\n\n# From the repository root, in separate terminals:\nnpm run dev:frontend\nnpm run dev:backend\nnpm run dev:indexer --workspace=@pegasus/backend',
        callout: 'These addresses are for the existing local Anvil deployment. A fresh Anvil instance has no deployed factory or payment token; redeploy them and update the addresses. The standalone contracts/script/Deploy.s.sol example does not deploy LaunchpadFactory. On chain 31337, the indexer defaults to zero confirmations.',
      },
      {
        heading: 'Connect safely',
        paragraphs: ['Open http://localhost:3000, connect an Anvil test account, and approve the wallet connection. Switch to Anvil Local before creating or trading. Never import a valuable mainnet account into a development setup.'],
        bullets: ['Run forge test from the contracts directory to execute the Solidity test suite.', 'The backend serves indexed project data; transaction approvals and writes are signed by your browser wallet.', 'Never put PINATA_JWT or database credentials in a NEXT_PUBLIC_ variable or commit them.'],
      },
    ],
  },
  {
    slug: 'creating-a-token',
    title: 'Creating a Token',
    summary: 'Set token metadata and economics, then create and initialize a project.',
    status: 'Anvil wallet flow available',
    sections: [
      {
        heading: 'Prepare the token',
        paragraphs: ['The creation wizard separates token identity, economics, review, and launch. Token names and symbols are sent to the factory with the supply, initial payment liquidity, graduation target, tax rates, and distribution shares.'],
        bullets: ['LaunchToken uses 18 decimals; payment-token decimals are read from the deployed payment token.', 'The initial supply, liquidity, and target must be positive, and the target must exceed initial liquidity.', 'Distribution shares must total exactly 100%.'],
      },
      {
        heading: 'Upload artwork',
        paragraphs: ['Choose a PNG, JPEG, or WebP image up to 5 MB. With a valid server-side Pinata JWT configured, the app uploads it through Pinata V3 and uses the returned ipfs:// CID as project metadata.'],
        callout: 'The default local-test URI is only a placeholder and does not resolve to a real image. Upload artwork or enter a real IPFS URI before publishing.',
      },
      {
        heading: 'Wallet transactions',
        paragraphs: ['The launch uses separate wallet confirmations: create the project, approve the new token and payment token for initial funding, then initialize the bonding curve. If a step is interrupted after project creation, the project may need initialization completed by its creator.'],
        bullets: ['Keep the creator wallet connected on the configured chain and funded with gas and initial payment tokens.', 'Review each wallet prompt; rejecting a prompt stops that transaction.', 'A successful launch is indexed asynchronously by the backend worker.'],
      },
    ],
  },
  {
    slug: 'bonding-curves',
    title: 'Bonding Curves',
    summary: 'Understand reserve-based pricing and the current on-chain quote.',
    status: 'On-chain quotes available',
    sections: [
      {
        heading: 'How the curve works',
        paragraphs: ['Each project has its own BondingCurve with sale-token and payment-token reserves. Buys add payment tokens and remove sale tokens; sells add sale tokens and remove payment tokens. The output changes with the reserve ratio, so a larger trade usually receives a different average price.'],
        bullets: ['getAmountOutBuy and getAmountOutSell are read-only quote methods.', 'Quotes include the curve fee and the token’s applicable buy or sell tax.', 'The detail page samples these methods against current reserves; the graph is a quote curve, not historical price data.'],
      },
      {
        heading: 'Interpreting a quote',
        paragraphs: ['A large token output can be valid when token supply is large relative to payment liquidity. For example, 100 mUSDC may quote many PANDA tokens when the project starts with a billion-token supply and modest liquidity. Compare the output units and reserves rather than treating the raw token count as a dollar value.'],
        callout: 'Very small sells may quote zero payment-token units because payment tokens can have only six decimals. Increase the amount until the quote is nonzero.',
      },
      {
        heading: 'Limits',
        paragraphs: ['A curve must be initialized before it can quote. Once graduated, its buy and sell functions stop accepting trades. A quote is not a guaranteed execution price; the transaction also enforces a minimum output to protect against slippage.'],
      },
    ],
  },
  {
    slug: 'trading',
    title: 'Trading',
    summary: 'Quote and submit buys or sells through the project bonding curve.',
    status: 'Wallet flow available',
    sections: [
      {
        heading: 'Buy',
        paragraphs: ['Enter a payment-token amount and wait for the on-chain getAmountOutBuy quote. The app asks the wallet to approve the curve to spend payment tokens, then submits the buy transaction with a minimum token output.'],
      },
      {
        heading: 'Sell',
        paragraphs: ['Enter the amount of project tokens to sell. The app quotes the payment-token output, asks the wallet to approve the curve to spend the project token, and then submits the sell transaction with a minimum payment output.'],
      },
      {
        heading: 'Before confirming',
        paragraphs: ['Trading requires a connected wallet on the launchpad chain, an initialized and non-graduated project, sufficient balance, and a successful token approval. The page uses 0.50% slippage tolerance for the minimum-output check.'],
        bullets: ['If the quote is zero, increase the amount; a rounded-to-zero trade cannot execute.', 'A wallet rejection is not a contract failure; retry and approve the wallet prompt.', 'Review the token, amount, output, network, and transaction details before signing.'],
      },
    ],
  },
  {
    slug: 'graduation',
    title: 'Graduation',
    summary: 'See what happens when the bonding curve reaches its target.',
    status: 'Threshold on-chain; migration is separate',
    sections: [
      {
        heading: 'Graduation threshold',
        paragraphs: ['Each curve has an immutable graduation target. When a buy raises the payment-token reserve to or above that target, BondingCurve marks itself graduated and emits Graduated. The curve then rejects further buys and sells. The owner can also call graduate after the target is reached.'],
      },
      {
        heading: 'After graduation',
        paragraphs: ['Graduation records the final reserves; it does not by itself create a DEX pool. Liquidity migration requires a separately configured and authorized LiquidityManager, router, factory, and lock-or-burn policy.'],
        callout: 'The current frontend does not provide a graduation or liquidity-migration control panel. Do not assume a displayed target means liquidity has already migrated.',
      },
    ],
  },
  {
    slug: 'liquidity',
    title: 'Liquidity',
    summary: 'Learn how the standalone manager migrates graduated curve reserves.',
    status: 'Contract module; not wired into the app',
    sections: [
      {
        heading: 'Liquidity migration flow',
        paragraphs: ['LiquidityManager can migrate reserves from a graduated curve after an owner configures a compatible V2 router and factory and approves the curve. It verifies the pair, supplies liquidity, and then either locks the LP tokens or burns them, depending on configuration.'],
        bullets: ['The locker, LP beneficiary, lock duration, slippage limit, and burn-or-lock choice must be configured.', 'Only approved curves can be migrated, and a migration can complete only once.', 'Token transfer-tax handling registers the verified pair as a trading venue.'],
      },
      {
        heading: 'Current availability',
        paragraphs: ['This contract module is not deployed or configured by the standard Anvil launch flow and is not callable from the current frontend. A graduated project therefore needs a separately operated migration setup before any DEX liquidity is available.'],
      },
    ],
  },
  {
    slug: 'presales',
    title: 'Presales',
    summary: 'Distinguish the presale contract modules from the current demo page.',
    status: 'Demo UI; no live purchase flow',
    sections: [
      {
        heading: 'Contract support',
        paragraphs: ['The repository contains Sale and TokenSale contracts for fixed-price sale mechanics such as funding inventory, time windows, purchase limits, collection of payment, and owner-controlled cancellation or withdrawal. These are separate from the LaunchpadFactory bonding-curve flow.'],
      },
      {
        heading: 'Current page status',
        paragraphs: ['The /presales page currently displays sample campaign values and does not read a deployed sale contract or submit a purchase transaction. The cards and displayed amounts are not live offers.'],
        callout: 'Do not send payment tokens based on the demo presale page. A production presale needs a deployed sale address, indexed sale state, wallet checks, and transaction handling.',
      },
    ],
  },
  {
    slug: 'allocation',
    title: 'Allocation',
    summary: 'Understand tax-distribution shares and the separate allocation contract.',
    status: 'Tax shares configured at launch',
    sections: [
      {
        heading: 'Launch distribution settings',
        paragraphs: ['The creator, treasury, liquidity, and burn percentages in the launch wizard are the shares used to distribute collected token taxes. They are not percentages of the initial token supply. The factory validates that all four shares total 100%.'],
        bullets: ['The initial token supply is minted to the creator and transferred to the curve during project initialization.', 'When a taxed transfer occurs, the token routes tax portions to the creator, treasury, liquidity receiver, and burn address.', 'The configured recipient addresses are recorded as part of the project setup.'],
      },
      {
        heading: 'Separate allocation module',
        paragraphs: ['Allocation.sol is a standalone contract for funding an inventory, assigning fixed token amounts to accounts, finalizing allocations, and allowing beneficiaries to claim. It is not deployed or integrated into the current project-creation wizard.'],
      },
    ],
  },
  {
    slug: 'vesting',
    title: 'Vesting',
    summary: 'Read about the standalone vesting contract and the demo-only page.',
    status: 'Contract module; UI is demo data',
    sections: [
      {
        heading: 'Vesting schedules',
        paragraphs: ['Vesting.sol supports funded schedules with a beneficiary, total amount, start time, cliff, duration, optional TGE unlock, and revocability. The owner creates schedules; beneficiaries call claim when tokens become available.'],
        bullets: ['Claims are limited to vested tokens not already claimed.', 'A revocable schedule freezes the vested amount at revocation; unvested inventory becomes unallocated.', 'The contract exposes vestedAmount and claimableAmount views.'],
      },
      {
        heading: 'Current page status',
        paragraphs: ['The /vesting page currently displays sample amounts and a sample unlock timeline. It is not connected to a deployed Vesting contract, so its claim button and numbers do not represent on-chain schedules or claimable balances.'],
      },
    ],
  },
  {
    slug: 'permissions',
    title: 'Permissions',
    summary: 'Know which wallet or contract can perform each protocol action.',
    status: 'Enforced by contracts',
    sections: [
      {
        heading: 'Project setup',
        paragraphs: ['Anyone can call createProject on the factory. The caller becomes the creator. Only that creator can call initializeProject, which transfers the configured token supply and initial payment liquidity into the bonding curve.'],
      },
      {
        heading: 'Operational roles',
        paragraphs: ['The factory configures each token and curve during setup. BondingCurve restricts liquidity-manager actions and owner-only graduation calls. LiquidityManager and standalone Sale, Allocation, and Vesting modules also have owner-gated administrative functions.'],
        callout: 'A contract module existing in source does not mean it is deployed, connected, or controlled by the app. Verify addresses and roles on the target chain before interacting.',
      },
    ],
  },
  {
    slug: 'fees',
    title: 'Fees',
    summary: 'Understand the curve fee, token taxes, and quote rounding.',
    status: 'Current contract defaults',
    sections: [
      {
        heading: 'Curve fee and token tax',
        paragraphs: ['The factory sets the bonding-curve fee to 100 basis points (1%). The creation wizard defaults buy and sell token taxes to 2% each and accepts values from 0% to 5%. A basis point is 0.01%.'],
        bullets: ['The curve fee is included in the quote math; the full payment amount still enters the curve reserve.', 'Buy and sell token taxes are applied by the LaunchToken transfer logic.', 'Tax shares route collected token tax among creator, treasury, liquidity receiver, and burn.'],
      },
      {
        heading: 'What the quote shows',
        paragraphs: ['Estimated receive is the contract quote in output-token units, formatted to a readable number of decimals. Actual execution can differ as reserves change; the trade transaction enforces the configured minimum output. Tiny trades can round to zero in the payment token’s smallest unit.'],
      },
    ],
  },
  {
    slug: 'security',
    title: 'Security',
    summary: 'Review safeguards and limitations before using the development app.',
    status: 'Not audited',
    sections: [
      {
        heading: 'Implemented safeguards',
        paragraphs: ['The Solidity modules use SafeERC20 for token operations, ReentrancyGuard on sensitive external flows, explicit input and role checks, exact-balance checks for supported transfers, and minimum-output parameters on curve trades.'],
      },
      {
        heading: 'Operational safety',
        paragraphs: ['The backend indexes public chain data and does not sign wallet transactions. The frontend keeps transaction approval in the user wallet. Keep provider JWTs and database URLs server-side, use test wallets on Anvil, and verify chain IDs and contract addresses.'],
      },
      {
        heading: 'Audit status',
        paragraphs: ['These controls are not a security audit. The protocol and application have not been independently audited, and this local development setup is not production-ready. Do not use real funds or rely on demo-only presale, vesting, or dashboard values.'],
      },
    ],
  },
];

export function getGuide(slug: string): Guide | undefined {
  return guides.find(guide => guide.slug === slug);
}
