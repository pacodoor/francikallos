// Integration test: ONLY Francikallos-Teste, no real Tally or production credentials.
// Configure a random temporary secret in integration_secrets for HEADER or HMAC mode.
import assert from "node:assert/strict";
import {createHmac,randomUUID} from "node:crypto";
import {QA_FORM_ID} from "../../supabase/functions/tally-client-intake-qa/handler.mjs";
const url="https://fijetnfxtbhauozgtnlp.supabase.co/functions/v1/tally-client-intake-qa";
const mode=process.env.FC1_QA_AUTH_MODE;
const secret=process.env.FC1_QA_WEBHOOK_SECRET;
if(!["header","hmac"].includes(mode)||!secret||secret.length<32){
  console.error("Set FC1_QA_AUTH_MODE (header|hmac) and a temporary QA-only secret locally.");process.exit(2);
}
const runId="fc1qa-"+randomUUID();
const fixture={
  eventId:runId+"-event",eventType:"FORM_RESPONSE",createdAt:new Date().toISOString(),
  data:{formId:QA_FORM_ID,submissionId:runId+"-submission",fields:[
    {label:"Nome completo",value:"QA Athlete"},
    {label:"E-mail",value:runId+"@example.invalid"},
    {label:"Data de nascimento",value:"1990-01-01"},
    {label:"Qual é o teu nível de compromisso neste momento?",value:9},
    {label:"Material",value:["b"],options:[{id:"a",text:"Halteres"},{id:"b",text:"Elásticos"}]}
  ]}
};
const sign=p=>createHmac("sha256",secret).update(JSON.stringify(p)).digest("base64");
const auth=p=>mode==="hmac"?{"Tally-Signature":sign(p)}:{"x-francikallos-webhook":secret};
async function call(body,headers={},method="POST"){
  const res=await fetch(url,{method,headers:{"content-type":"application/json",...headers},redirect:"error",signal:AbortSignal.timeout(15000),...(method==="POST"?{body:typeof body==="string"?body:JSON.stringify(body)}:{})});
  let parsed=null;try{parsed=await res.json();}catch{}
  return {status:res.status,body:parsed};
}
async function expected(label,status,p,h={},method="POST"){
  const r=await call(p,h,method);
  assert.equal(r.status,status,label);
  console.log("PASS",label,r.status);return r.body;
}
try{
  console.log("QA-only run:",runId,mode); // no secrets or payloads printed
  await expected("GET rejected",405,null,{},"GET");
  await expected("Missing credentials",401,fixture);
  await expected("Invalid credentials",401,fixture,{"x-francikallos-webhook":"invalid","Tally-Signature":"invalid"});
  if(mode==="hmac"){
    await expected("No header downgrade",401,fixture,{"x-francikallos-webhook":secret});
    const altered=structuredClone(fixture);altered.data.fields[3].value=1;
    await expected("Tampered body",401,altered,auth(fixture));
  }
  const badForm={...fixture,data:{...fixture.data,formId:"not-qa"}};
  await expected("Wrong form",400,badForm,auth(badForm));
  const badId=structuredClone(fixture);badId.data.fields[1].value="fixture@wrong.invalid";
  await expected("Non-QA identity",422,badId,auth(badId));
  const body=await expected("Valid fixture",200,fixture,auth(fixture));
  assert.deepEqual(body,{ok:true,status:"pending"});
  const duplicate=await expected("Duplicate event",200,fixture,auth(fixture));
  assert.equal(duplicate?.duplicate,true);
  const retry={...fixture,eventId:runId+"-new-event"};
  assert.equal((await expected("Duplicate submission",200,retry,auth(retry)))?.duplicate,true);
  console.log("PASS transport; confirm exactly one pending record by run ID, validate fields and remove QA fixture.");
}catch(e){console.error("FAIL QA transport:",e.name,e.message);process.exitCode=1;}
