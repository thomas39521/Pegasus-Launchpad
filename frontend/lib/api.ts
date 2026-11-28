const base=process.env.NEXT_PUBLIC_API_URL||"http://localhost:4000/api/v1";
export async function api<T>(path:string):Promise<T>{const r=await fetch(`${base}${path}`,{cache:"no-store"});if(!r.ok)throw new Error(`API ${r.status}`);return r.json();}
