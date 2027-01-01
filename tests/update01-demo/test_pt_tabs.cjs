// Isolated session lifecycle regression. All storage and requests are simulated.
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const src=fs.readFileSync(path.resolve(__dirname,'../../index.html'),'utf8');
const listeners={};
let stored={user:{id:'qa'},refresh_token:'fixture'},reloads=0,finish;
const ctx=vm.createContext({
  window:{addEventListener:(name,fn)=>listeners[name]=fn},
  PT_USER:stored.user,PT_SESSION_KEY:'test',SURL:'https://test.invalid',SKEY:'test',
  S:{clients:[{}],workouts:[{}]},_ptAuthEpoch:0,_refreshPromise:null,
  localStorage:{getItem:()=>JSON.stringify(stored),setItem:(_,s)=>{stored=JSON.parse(s)}},
  location:{reload(){reloads++}},
  document:{body:{hidden:false},getElementById:()=>({style:{}}),querySelectorAll:()=>[]},
  setAnonHeaders(){ctx.PT_USER=null},setAuthHeaders(){throw Error('unexpected session')},
  ptAuthorizationRequired:()=>true,fetch:()=>new Promise(resolve=>{finish=resolve})
});
vm.runInContext(src.slice(src.indexOf('function readStoredPTSession()'),src.indexOf('function loadPTSession()')),ctx);
(async()=>{
  const refresh=ctx.refreshPTSession(true);
  const event={storageArea:ctx.localStorage,key:'test'};
  stored.access_token='same-user-refresh';
  listeners.storage(event);
  assert.equal(reloads,0);
  stored=null;
  listeners.storage(event);
  finish({ok:true,json:async()=>({user:{id:'qa'},access_token:'late'})});
  await assert.rejects(refresh,/Sessão terminada/);
  assert.equal(stored,null);
  assert.equal(ctx.PT_USER,null);
  assert.equal(ctx.S.clients.length+ctx.S.workouts.length,0);
  assert.equal(ctx.document.body.hidden,true);
  assert.equal(reloads,1);
  ctx.PT_USER={id:'qa'};
  stored={user:{id:'qa-new'},access_token:'new'};
  listeners.storage(event);
  assert.equal(reloads,2);
  assert.equal(stored.user.id,'qa-new');
  console.log('PASS cross-tab sign-out, account change and late refresh');
})().catch(err=>{console.error(err);process.exitCode=1});
