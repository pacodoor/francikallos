import assert from "node:assert/strict";
import { createHmac,randomBytes,webcrypto } from "node:crypto";
import { createHandler,QA_FORM_ID } from "../../supabase/functions/tally-client-intake-qa/handler.mjs";
if(!globalThis.crypto)globalThis.crypto=webcrypto;
const secret=randomBytes(32).toString("hex");
let mode="header",configured=true,fail=false;
const rows=[];
const handler=createHandler({getAuth:async()=>configured?{mode,secret}:null,persist:async(r)=>{
  if(fail)return {error:{code:"XX000"}};
  if(rows.some(x=>x.tally_event_id===r.tally_event_id||x.tally_submission_id===r.tally_submission_id))return {error:{code:"23505"}};
  rows.push(r);return {};
}});
const fixture=(n="one")=>({
  eventId:"fc1qa-event-"+n,eventType:"FORM_RESPONSE",createdAt:"2027-01-01T10:00:00Z",
  data:{formId:QA_FORM_ID,submissionId:"fc1qa-sub-"+n,fields:[
    {label:"Nome completo",value:"QA Athlete"},
    {label:"E-mail",value:"fc1qa-"+n+"@example.invalid"},
    {label:"Data de nascimento",value:"1990-01-01"},
    {label:"Qual é o teu nível de compromisso neste momento?",value:9},
    {label:"Material",value:["b"],options:[{id:"a",text:"Halteres"},{id:"b",text:"Elásticos"}]}
  ]}
});
const header={"x-francikallos-webhook":secret};
const sig=p=>createHmac("sha256",secret).update(JSON.stringify(p)).digest("base64");
const request=async(body,headers={},method="POST")=>{
  const r=await handler(new Request("https://test.example.invalid/qa",{method,headers:{"content-type":"application/json",...headers},...(method==="POST"?{body:typeof body==="string"?body:JSON.stringify(body)}:{})}));
  return {status:r.status,body:await r.json()};
};
assert.equal((await request(fixture(),{},"GET")).status,405);
assert.equal((await request(fixture())).status,401);
assert.equal((await request(fixture(),{"x-francikallos-webhook":"wrong"})).status,401);
configured=false;assert.equal((await request(fixture(),header)).status,503);configured=true;
assert.equal((await request("{not-json",header)).status,400);
assert.equal((await request("x".repeat(132000),header)).status,413);
let bad=fixture();bad.data.formId="not-qa";assert.equal((await request(bad,header)).status,400);
bad=fixture();bad.data.fields[1].value="real@other.invalid";assert.equal((await request(bad,header)).status,422);
bad=fixture();bad.data.fields.push({label:"__proto__",value:"bad"});assert.equal((await request(bad,header)).status,400);
assert.equal(rows.length,0);
assert.deepEqual((await request(fixture(),header)).body,{ok:true,status:"pending"});
assert.deepEqual(rows[0].answers.Material,["Elásticos"]);
assert.equal(rows[0].answers["Qual é o teu nível de compromisso neste momento?"],9);
assert.equal(rows[0].answers["Data de nascimento"],"1990-01-01");
assert.equal((await request(fixture(),header)).body.duplicate,true);
const duplicate=fixture();duplicate.eventId="fc1qa-other-event";assert.equal((await request(duplicate,header)).body.duplicate,true);
assert.equal(rows.length,1);
mode="hmac";const two=fixture("two");
assert.equal((await request(two,header)).status,401); // NO downgrade to shared header.
assert.equal((await request(two,{"Tally-Signature":"bad"})).status,401);
const modified=structuredClone(two);modified.data.fields[3].value=1;
assert.equal((await request(modified,{"Tally-Signature":sig(two)})).status,401);
assert.deepEqual((await request(two,{"Tally-Signature":sig(two)})).body,{ok:true,status:"pending"});
assert.equal((await request(two,{"Tally-Signature":sig(two)})).body.duplicate,true);
assert.equal(rows.length,2);
fail=true;const three=fixture("three");assert.equal((await request(three,{"Tally-Signature":sig(three)})).status,500);
console.log("PASS QA Edge handler: valid/invalid header, strict HMAC/no fallback, tampering, malformed/oversize JSON, fixture isolation, option mapping, duplicate event and submission, fail-closed persistence");
