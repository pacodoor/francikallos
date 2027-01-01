// Test-only adapter. No listener, external URL, deployed function or real credentials.
const {createHmac,randomBytes,timingSafeEqual}=require('node:crypto');
const assert=require('node:assert/strict');
const key=randomBytes(32);
const sign=body=>createHmac('sha256',key).update(body).digest('base64');
const rows=new Map();
async function receive(request){
  const body=await request.text();
  const actual=Buffer.from(request.headers.get('Tally-Signature')||'','base64');
  const expected=Buffer.from(sign(body),'base64');
  if(actual.length!==expected.length||!timingSafeEqual(actual,expected))return 401;
  let event;
  try{event=JSON.parse(body)}catch{return 400}
  const {eventId,eventType,data}=event||{};
  if(eventType!=='FORM_RESPONSE'||!eventId||data?.formId!=='fc1_form'||!Array.isArray(data.fields))return 400;
  const answers=Object.fromEntries(data.fields.map(f=>[f.label,f.value]));
  const {Nome:full_name,Email:email}=answers;
  if(!full_name||!email?.endsWith('@example.invalid'))return 400;
  const row={tally_event_id:eventId,tally_form_id:data.formId,full_name,email,submitted_at:data.createdAt,answers};
  if(rows.has(eventId))return JSON.stringify(rows.get(eventId))===JSON.stringify(row)?200:409;
  rows.set(eventId,row);
  return 201;
}
function submit(body,sig=sign(body)){
  return receive(new Request('https://qa.invalid/fixture',{method:'POST',body,headers:{'Tally-Signature':sig}}));
}
function fixture(id,value){
  return JSON.stringify({eventId:id,eventType:'FORM_RESPONSE',data:{formId:'fc1_form',createdAt:'2026-12-30',fields:[
    {label:'Nome',value:'Ficha fictícia'},{label:'Email',value:'fc1@example.invalid'},
    {label:'Data de nascimento',value:'1990-01-01'},
    {label:'Qual é o teu nível de compromisso neste momento?',value}
  ]}});
}
(async()=>{
  const a=fixture('fc1_approve_after_cutover','9'),b=fixture('fc1_attach_after_cutover','8');
  assert.equal(await submit(a,''),401);
  assert.equal(await submit(b,sign(a)),401);
  assert.equal(await submit('{'),400);
  assert.equal(await submit('{}'),400);
  assert.equal(rows.size,0);
  assert.equal(await submit(a),201);
  assert.equal(await submit(a),200);
  assert.equal(await submit(fixture('fc1_approve_after_cutover','8')),409);
  assert.equal(await submit(b),201);
  assert.equal(rows.size,2);
  if(process.argv.includes('--fixtures'))process.stdout.write(JSON.stringify([...rows.values()]));
  else console.log('PASS synthetic Tally contract (no deployed receiver)');
})().catch(()=>{process.exitCode=1});
