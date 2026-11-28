import {Router} from "express"; import {listProjects,getProject} from "../services/project.service.js";
export const projectRouter=Router();
projectRouter.get("/",async(req,res,next)=>{try{res.json({success:true,...await listProjects(Number(req.query.page)||1,Number(req.query.limit)||20)})}catch(e){next(e)}});
projectRouter.get("/:id",async(req,res,next)=>{try{const p=await getProject(req.params.id);if(!p)return res.status(404).json({success:false,error:"Project not found"});res.json({success:true,project:p})}catch(e){next(e)}});
