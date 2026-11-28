import {prisma} from "../lib/prisma.js";
export async function listActivity(page=1,limit=50){const take=Math.min(Math.max(limit,1),100);const skip=(Math.max(page,1)-1)*take;const [items,total]=await Promise.all([prisma.chainEvent.findMany({skip,take,orderBy:{blockNumber:"desc"}}),prisma.chainEvent.count()]);return {items,total,page:Math.max(page,1),limit:take};}
