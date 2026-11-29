import 'dotenv/config';
import express from 'express';
import cors from 'cors';
import helmet from 'helmet';

const app=express();
app.use(helmet());
app.use(cors({origin:process.env.FRONTEND_URL?.split(',')??['http://localhost:3000']}));
app.use(express.json());
const projects=[
 {projectId:'1',name:'Pegasus',symbol:'PEG',tokenAddress:'0x0000000000000000000000000000000000000001',price:'0.002481',progress:74,volume:'842000',holders:4821},
 {projectId:'2',name:'Shiba Dream',symbol:'SHIBD',tokenAddress:'0x0000000000000000000000000000000000000002',price:'0.001842',progress:68,volume:'721000',holders:3920}
];
app.get('/api/v1',(_,res)=>res.json({name:'Pegasus Launchpad API',version:'1.0.0'}));
app.get('/api/v1/health',(_,res)=>res.json({ok:true,chainId:Number(process.env.CHAIN_ID||11155111)}));
app.get('/api/v1/projects',(req,res)=>{const page=Number(req.query.page||1),limit=Math.min(Number(req.query.limit||20),100);res.json({page,limit,total:projects.length,items:projects.slice((page-1)*limit,page*limit)});});
app.get('/api/v1/projects/:id',(req,res)=>{const p=projects.find(x=>x.projectId===req.params.id);if(!p)return res.status(404).json({error:'Project not found'});res.json(p);});
app.get('/api/v1/activity',(_,res)=>res.json({items:[],page:1,limit:50,total:0}));
app.listen(Number(process.env.PORT||4000),()=>console.log(`Pegasus API listening on ${process.env.PORT||4000}`));
