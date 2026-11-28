import {Router} from "express"; import {listActivity} from "../services/activity.service.js";
export const activityRouter=Router(); activityRouter.get("/",async(req,res,next)=>{try{res.json({success:true,...await listActivity(Number(req.query.page)||1,Number(req.query.limit)||50)})}catch(e){next(e)}});
