import type {RequestHandler,ErrorRequestHandler} from "express";
export const notFoundHandler:RequestHandler=(_req,res)=>res.status(404).json({success:false,error:"Route not found"});
export const errorHandler:ErrorRequestHandler=(err,_req,res,_next)=>{console.error(err);res.status(500).json({success:false,error:"Internal server error"})};
