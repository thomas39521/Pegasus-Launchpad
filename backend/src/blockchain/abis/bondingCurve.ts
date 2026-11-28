export const bondingCurveAbi=[
 {type:"function",name:"spotPrice",stateMutability:"view",inputs:[],outputs:[{type:"uint256"}]},
 {type:"function",name:"tokenBalance",stateMutability:"view",inputs:[],outputs:[{type:"uint256"}]},
 {type:"function",name:"paymentBalance",stateMutability:"view",inputs:[],outputs:[{type:"uint256"}]},
 {type:"function",name:"buyTaxBps",stateMutability:"view",inputs:[],outputs:[{type:"uint256"}]},
 {type:"function",name:"sellTaxBps",stateMutability:"view",inputs:[],outputs:[{type:"uint256"}]},
 {type:"event",name:"Bought",anonymous:false,inputs:[{indexed:true,name:"buyer",type:"address"},{indexed:false,name:"paymentIn",type:"uint256"},{indexed:false,name:"tokensOut",type:"uint256"}]},
 {type:"event",name:"Sold",anonymous:false,inputs:[{indexed:true,name:"seller",type:"address"},{indexed:false,name:"tokensIn",type:"uint256"},{indexed:false,name:"paymentOut",type:"uint256"}]},
 {type:"event",name:"Graduated",anonymous:false,inputs:[]}
] as const;
