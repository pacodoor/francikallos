import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.57.4";
import { createHandler, QA_HEADER_KEY, QA_SIGNING_KEY } from "./handler.mjs";

// Hard fail if anyone accidentally tries to deploy this QA-only adapter elsewhere.
const QA_URL = "https://fijetnfxtbhauozgtnlp.supabase.co";
const url=Deno.env.get("SUPABASE_URL");
const serviceKey=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
if(url!==QA_URL||!serviceKey)throw new Error("QA project only");
const sb=createClient(url,serviceKey,{auth:{persistSession:false}});
Deno.serve(createHandler({
  getAuth:async()=>{
    const {data,error}=await sb.from("integration_secrets").select("key,secret").in("key",[QA_HEADER_KEY,QA_SIGNING_KEY]);
    if(error)throw new Error("QA authentication configuration unavailable");
    const signing=data?.find(x=>x.key===QA_SIGNING_KEY);
    if(signing)return {mode:"hmac",secret:signing.secret};
    const header=data?.find(x=>x.key===QA_HEADER_KEY);
    return header?{mode:"header",secret:header.secret}:null;
  },
  persist:async(record)=>await sb.from("pending_client_intakes").insert(record)
}));
