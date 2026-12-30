const assert=require('node:assert/strict');
const fs=require('node:fs');const vm=require('node:vm');const {webcrypto}=require('node:crypto');
const store=new Map();const localStorage={getItem:k=>store.get(k)||null,setItem:(k,v)=>store.set(k,v)};
const env={localStorage,location:{hash:'',search:'',origin:'https://demo.invalid',pathname:'/'},window:{},document:{addEventListener(){}},crypto:webcrypto,Response,Headers,URL,URLSearchParams,structuredClone,Date,console,Map,Set};
vm.createContext(env);vm.runInContext(fs.readFileSync(require('node:path').join(__dirname,'demo-backend.js'),'utf8'),env);
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const A=id(1),B=id(2),H=id(14),BH=id(24);
async function request(path,data,auth='demo-pt',method='POST'){const r=await env.window.fetch('https://francikallos-demo.invalid/rest/v1/'+path,{method,headers:{Authorization:'Bearer '+auth},...(method==='GET'?{}:{body:JSON.stringify(data)})});return {status:r.status,data:await r.json()}}
async function rpc(name,args,auth){return request('rpc/'+name,args,auth)}
(async()=>{
const s=(await rpc('fc1_pt_get',{})).data.find(x=>x.block_id===BH);assert.equal(s.logs.length,2);
const copy=await rpc('fc1_pt_copy_workout',{p_source:H,p_client:B,p_title:'Cópia histórica'});
assert.equal(copy.status,200);const wid=copy.data;
const plans=(await rpc('fc1_pt_get',{})).data,r=plans.find(x=>x.workout_id===wid);
assert.equal(r.logs.length,0);assert.equal(r.locked_at,null);assert.notEqual(r.plan[0].id,s.plan[0].id);assert.deepEqual(r.plan[0].fields,s.plan[0].fields);
assert.equal((await request('workouts?id=eq.'+wid,undefined,'demo-pt','GET')).data[0].status,'prep');
assert.equal((await request('scores?workout_id=eq.'+wid,undefined,'demo-pt','GET')).data.length,0);
assert.equal((await request('completions?workout_id=eq.'+wid,undefined,'demo-pt','GET')).data.length,0);
assert.equal((await rpc('fc1_pt_copy_block',{p_source:BH,p_client:B,p_target:wid})).status,200);
assert.equal((await rpc('fc1_pt_get',{})).data.filter(x=>x.workout_id===wid).length,2);
const t=await rpc('fc1_pt_save_template',{p_source:H,p_name:'Modelo'});
assert.equal(t.status,200);const template=(await request('workout_templates?id=eq.'+t.data,undefined,'demo-pt','GET')).data[0];
assert(template.blocks[0].fc1_plan.length);assert(!('logs'in template.blocks[0]));
const restored=await rpc('fc1_pt_save_workout',{p_workout:null,p_client:A,p_meta:{title:'Modelo aplicado'},p_blocks:template.blocks});
assert.equal(restored.status,200);
assert.equal((await rpc('fc1_pt_get',{})).data.find(x=>x.workout_id===restored.data).logs.length,0);
assert.equal((await rpc('fc1_pt_copy_workout',{p_source:H,p_client:B},'demo-anon')).status,403);
assert.equal((await rpc('fc1_pt_copy_block',{p_source:BH,p_client:A,p_target:H})).status,403);
console.log('PASS: mock copy + history isolation + new ids + copy block + model + apply + denied client + denied completed target')
})().catch(e=>{console.error(e);process.exit(1)})
