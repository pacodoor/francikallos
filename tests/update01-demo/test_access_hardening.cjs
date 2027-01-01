// Synthetic tests only: no network or access to production.
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const source=fs.readFileSync(path.resolve(__dirname,'../../index.html'),'utf8');
for(const m of source.matchAll(/<script(?:\s[^>]*)?>([\s\S]*?)<\/script>/gi))new vm.Script(m[1]);
const slice=(a,b)=>{const i=source.indexOf(a),j=source.indexOf(b,i);assert(i>=0&&j>i);return source.slice(i,j)};
function element(){
  return {style:{},value:'',textContent:'',children:[],className:'',classList:{add(){},remove(){}},querySelector(){return null},appendChild(e){this.children.push(e)},replaceChildren(){this.children=[];this.textContent='';this._html=''},remove(){this.removed=true},set innerHTML(x){this._html=x;this.children=[];this.textContent=''},get innerHTML(){return this._html||''}};
}
const elements=new Map();const get=id=>{if(!elements.has(id))elements.set(id,element());return elements.get(id)};
const events={},docEvents={};let clock=1000,monotonic=1000,nextTimer=0,tasks=new Map(),ptLoads=0,ptLogin=0;
const window={addEventListener:(name,fn)=>{events[name]=fn}};
const document={hidden:false,getElementById:get,querySelectorAll:()=>[],querySelector:()=>null,createElement:element,addEventListener:(name,fn)=>{docEvents[name]=fn}};
const navigator={onLine:true};
const ctx=vm.createContext({window,document,navigator,console,URLSearchParams,location:{hash:'#fc1='+'a'.repeat(64),search:'',reload(){}},performance:{now:()=>monotonic},Date:{now:()=>clock},setTimeout:(fn,delay)=>{tasks.set(++nextTimer,{fn,delay});return nextTimer},clearTimeout:id=>tasks.delete(id),setInterval:()=>++nextTimer,clearInterval:id=>tasks.delete(id),FC1_LINKS_ENABLED:true,FC1_RELEASE_ENABLED:true,FC1_LEGACY_ALLOWED:false,
  S:{workouts:[],blocks:[],clients:[],videos:[],scores:[],completions:[]},
  FC1:{reset(){},load:async()=>true},timers:{},_blockRegistry:{},_feedbackWorkoutId:null,_feedbackDifficulty:null,_feedbackEffort:null,_feedbackDiscomfort:null,
  _ptAuthEpoch:0,clearPTSession(){},showLogin(){ptLogin++},ensureFreshSession:async()=>({}),setupNav(){},loadAll:async()=>{ptLoads++},refreshCloudWorkoutTemplates:async()=>{},renderDashboard(){},requestNotifPermission(){},startPolling(){},
  sb:{rpc:async()=>{throw Error('Unexpected mocked RPC')}}
});
function run(s){return vm.runInContext(s,ctx)}
run(slice('function ptAuthorizationRequired(){','function logoutPT(){'));
run(slice('let _cvLoadGeneration=0;','async function showClientView(token){'));
run(slice('async function showClientView(token){','function showClientArea(area){'));
run(slice('async function silentSync(){','function renderClientBlock('));
run(slice('function hasSecureFragment(){','async function saveClientScore('));
const advance=(ms)=>{clock+=ms;monotonic+=ms};
const active=()=>{
  navigator.onLine=true;
  run("++_cvLoadGeneration;_cvResumeAllowed=false;window._cvClientId='A';window._cvRefreshToken=true;S.workouts=[{id:'W'}];S.blocks=[{id:'B'}];window._annualRecap={secret:'fictitious'};window._cvVisibleIds=['W'];grantClientLease(clientCheckStarted(),_cvLoadGeneration)");
};
const assertCleared=()=>{
  assert.equal(run("S.workouts.length+S.blocks.length+S.scores.length"),0);
  assert.equal(window._cvClientId,null);assert.equal(window._annualRecap,null);
  assert.equal(run("clientLeaseIsFresh()"),false);
  assert.equal(get('clientViewContent').children.length,1);
};
const proof={client_id:'A',workouts:[{id:'W',status:'sent'}],completions:[]};
async function main(){
  ctx.sb.rpc=async(name)=>{assert.equal(name,'fc1_pt_link_status');return {data:null,error:{code:'42501'}}};
  assert.equal(await run('initAdminApp()'),false);
  assert.equal(get('navTabs').style.display,'none');assert.equal(ptLoads,0);assert.equal(ptLogin,1);
  assert.match(get('loginError').textContent,/Acesso recusado/);
  ctx.sb.rpc=async()=>({data:[],error:null});
  await run('initAdminApp()');
  assert.equal(get('navTabs').style.display,'flex');assert.equal(ptLoads,1);
  console.log('PASS PT authorization gate: unauthorized denied, authorized empty list accepted');

  active();
  let resolve;ctx.sb.rpc=()=>new Promise(r=>resolve=r);
  const old=run('silentSync()');navigator.onLine=false;events.offline();
  assertCleared();resolve({data:proof,error:null});await old;assertCleared();
  console.log('PASS offline immediately clears data; late authorized poll cannot restore it');

  active();ctx.sb.rpc=async()=>({data:null,error:{code:'42501',status:403}});
  await run('silentSync()');assertCleared();assert.equal(run('_cvResumeAllowed'),false);
  console.log('PASS explicit server revocation clears data and does not auto-resume');

  active();ctx.sb.rpc=()=>new Promise(r=>resolve=r);
  const delayed=run('silentSync()');
  advance(15001);
  resolve({data:proof,error:null});await delayed;assertCleared();
  console.log('PASS delayed success after lease expiry rejected');

  active();const initial=clock;advance(4000);
  ctx.sb.rpc=()=>new Promise(r=>resolve=r);
  const timely=run('silentSync()');advance(2000);resolve({data:proof,error:null});await timely;
  assert.equal(run('_cvLease.start.wall'),initial+4000);
  assert.equal(run('clientLeaseIsFresh()'),true);
  advance(13001); // 15s from request start, not 15s from receipt
  assert.equal(run('guardSecureClientAccess()'),false);assertCleared();
  console.log('PASS lease bounded from request start, not receipt; guard fails closed');

  active();advance(15001);
  const task=[...tasks.values()].at(-1);assert(task);task.fn();assertCleared();
  console.log('PASS independent expiry timer clears data if no response arrives');

  active();events.pagehide();assertCleared();
  console.log('PASS pagehide clears state before potential back-forward cache');

  // Load a previously valid bundle; revoke before the final authorization proof.
  navigator.onLine=true;ctx.sb.rpc=async(name)=>{
    if(name==='fc1_client_bundle')return {data:{client:{id:'A',name:'Fictional'},workouts:[{id:'W',status:'sent'}],blocks:[],videos:[],exercise_library:[],completions:[],scores:[]}};
    assert.equal(name,'fc1_client_poll');return {data:null,error:{code:'42501'}};
  };
  await run("showClientView('a'.repeat(64))");assertCleared();
  console.log('PASS delayed bundle followed by revocation cannot render');

  active();ctx.sb.rpc=async()=>({data:null,error:{message:'Offline transport failure'}});
  await run('silentSync()');assertCleared();assert.equal(run('_cvResumeAllowed'),true);
  console.log('PASS transport error fails closed with retry offered');
}
main().catch(e=>{console.error(e);process.exitCode=1});
