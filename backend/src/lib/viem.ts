import {createPublicClient,http,defineChain} from "viem";
import {env} from "../config/env.js";
const chain=defineChain({id:env.CHAIN_ID,name:`Pegasus Chain ${env.CHAIN_ID}`,nativeCurrency:{name:"Native",symbol:"ETH",decimals:18},rpcUrls:{default:{http:[env.RPC_URL]}}});
export const publicClient=createPublicClient({chain,transport:http(env.RPC_URL)});
