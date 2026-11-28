export const factoryAbi = [
  {type:'event',name:'ProjectCreated',inputs:[
    {indexed:true,name:'projectId',type:'uint256'},{indexed:true,name:'creator',type:'address'},{indexed:true,name:'token',type:'address'},
    {indexed:false,name:'bondingCurve',type:'address'},{indexed:false,name:'treasury',type:'address'},
    {indexed:false,name:'liquidityReceiver',type:'address'},{indexed:false,name:'liquidityManager',type:'address'},
    {indexed:false,name:'initialTokenSupply',type:'uint256'},{indexed:false,name:'initialPaymentLiquidity',type:'uint256'},
    {indexed:false,name:'graduationTarget',type:'uint256'},{indexed:false,name:'imageURI',type:'string'}
  ]},
  {type:'event',name:'ProjectInitialized',inputs:[
    {indexed:true,name:'projectId',type:'uint256'},{indexed:true,name:'creator',type:'address'},
    {indexed:true,name:'bondingCurve',type:'address'},{indexed:false,name:'tokenAmount',type:'uint256'},
    {indexed:false,name:'paymentAmount',type:'uint256'}
  ]}
] as const;

export const curveAbi = [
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
  ]}
] as const;

export const tokenAbi = [
  {type:'function',name:'name',stateMutability:'view',inputs:[],outputs:[{name:'',type:'string'}]},
  {type:'function',name:'symbol',stateMutability:'view',inputs:[],outputs:[{name:'',type:'string'}]},
  {type:'function',name:'imageURI',stateMutability:'view',inputs:[],outputs:[{name:'',type:'string'}]},
] as const;
