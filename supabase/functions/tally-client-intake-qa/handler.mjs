// Test-only handler for Francikallos. The real Tally form and secret are never used.
export const QA_FORM_ID = "FC1-QA-FORM-20270101";
export const QA_HEADER_KEY = "tally_client_intake_qa";
export const QA_SIGNING_KEY = "tally_client_intake_qa_signing";
const encoder = new TextEncoder();
const MAX_BODY = 128 * 1024;
const json = (value,status=200) => new Response(JSON.stringify(value),{
  status,headers:{"content-type":"application/json","cache-control":"no-store"}
});
async function equalSecret(a,b){
  if(typeof a!=="string"||typeof b!=="string"||!a||!b||a.length>4096||b.length>4096)return false;
  const [x,y]=await Promise.all([a,b].map(async value=>new Uint8Array(await crypto.subtle.digest("SHA-256",encoder.encode(value)))));
  let mismatch=0;for(let i=0;i<x.length;i++)mismatch|=x[i]^y[i];return mismatch===0;
}
async function verifySignature(payload,signature,secret){
  // Tally documents HMAC-SHA256 of JSON.stringify(payload), encoded as base64.
  if(typeof signature!=="string"||! /^[A-Za-z0-9+/]{43}=$/.test(signature))return false;
  try{
    const key=await crypto.subtle.importKey("raw",encoder.encode(secret),{name:"HMAC",hash:"SHA-256"},false,["verify"]);
    const bytes=Uint8Array.from(atob(signature),c=>c.charCodeAt(0));
    return await crypto.subtle.verify("HMAC",key,bytes,encoder.encode(JSON.stringify(payload)));
  }catch{return false;}
}
async function readJson(req){
  const declared=req.headers.get("content-length");
  if(declared!==null&&Number(declared)>MAX_BODY)throw new RangeError("too_large");
  const reader=req.body?.getReader();
  if(!reader)throw new SyntaxError("invalid_json");
  const parts=[];let total=0;
  try{
    while(true){
      const {done,value}=await reader.read();if(done)break;
      total+=value.byteLength;
      if(total>MAX_BODY){void reader.cancel();throw new RangeError("too_large");}
      parts.push(value);
    }
  }finally{reader.releaseLock();}
  const bytes=new Uint8Array(total);let offset=0;
  for(const part of parts){bytes.set(part,offset);offset+=part.length;}
  return JSON.parse(new TextDecoder("utf-8",{fatal:true}).decode(bytes));
}
const safeId=(value)=>typeof value==="string"&&/^fc1qa-[a-zA-Z0-9_-]{1,100}$/.test(value);
function answer(f){
  const v=f.value;
  if(Array.isArray(v)&&Array.isArray(f.options)){
    return f.options.filter(o=>o&&v.includes(o.id)).map(o=>String(o.text??""));
  }
  return v??null;
}
function makeRecord(p){
  if(!p||p.eventType!=="FORM_RESPONSE"||p.data?.formId!==QA_FORM_ID||!Array.isArray(p.data.fields))return {error:"invalid_event",status:400};
  const eventId=p.eventId,submissionId=p.data.submissionId||p.data.responseId;
  // Prevent a real Tally submission or accidental customer data from reaching the QA table.
  if(!safeId(eventId)||!safeId(submissionId)||p.data.fields.length>100)return {error:"invalid_fixture",status:400};
  const answers=Object.create(null);
  for(const f of p.data.fields){
    if(!f||typeof f.label!=="string")continue;
    const label=f.label.trim();
    if(!label)continue;
    if(label.length>300||["__proto__","prototype","constructor"].includes(label)||Object.hasOwn(answers,label))return {error:"invalid_field",status:400};
    answers[label]=answer(f);
  }
  const name=typeof answers["Nome completo"]==="string"?answers["Nome completo"].trim():"";
  const email=typeof answers["E-mail"]==="string"?answers["E-mail"].trim().toLowerCase():"";
  if(!/^QA [A-Za-z0-9 _-]{1,100}$/.test(name)||!/^fc1qa-[a-z0-9_-]{1,100}@example\.invalid$/.test(email)){
    return {error:"invalid_fixture_identity",status:422};
  }
  const stamp=p.data.createdAt||p.createdAt||new Date().toISOString();
  if(typeof stamp!=="string"||!Number.isFinite(Date.parse(stamp)))return {error:"invalid_timestamp",status:400};
  return {record:{tally_event_id:eventId,tally_submission_id:submissionId,tally_form_id:QA_FORM_ID,
    submitted_at:new Date(stamp).toISOString(),full_name:name,email,answers,status:"pending"}};
}
// The mode is configured server-side, NOT chosen by a request.
// Header mode tests the mechanism used in production today. HMAC mode exercises
// the separate candidate signing mechanism; if enabled there is NO header fallback.
export function createHandler({getAuth,persist}){
  return async(req)=>{
    if(req.method!=="POST")return json({error:"method_not_allowed"},405);
    if(!req.headers.get("x-francikallos-webhook")&&!req.headers.get("tally-signature"))return json({error:"unauthorized"},401);
    let auth;
    try{auth=await getAuth();}catch{return json({error:"server_configuration"},503);}
    if(!auth||!["header","hmac"].includes(auth.mode)||typeof auth.secret!=="string"||auth.secret.length<32)return json({error:"server_configuration"},503);
    if(auth.mode==="header"&&!await equalSecret(req.headers.get("x-francikallos-webhook"),auth.secret))return json({error:"unauthorized"},401);
    let p;
    try{p=await readJson(req);}catch(e){return e instanceof RangeError?json({error:"payload_too_large"},413):json({error:"invalid_json"},400);}
    if(auth.mode==="hmac"&&!await verifySignature(p,req.headers.get("tally-signature"),auth.secret))return json({error:"unauthorized"},401);
    const {record,error,status}=makeRecord(p);
    if(error)return json({error},status);
    try{
      const result=await persist(record);
      if(result?.error?.code==="23505")return json({ok:true,duplicate:true});
      if(result?.error)return json({error:"pending_intake_failed"},500);
      return json({ok:true,status:"pending"});
    }catch{return json({error:"pending_intake_failed"},500);}
  };
}
