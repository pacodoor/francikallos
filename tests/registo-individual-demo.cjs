const fs=require('fs'),vm=require('vm'),assert=require('node:assert/strict');
const html=fs.readFileSync('registo-individual-teste.html','utf8');const js=html.match(/<script>([\s\S]*?)<\/script>/)[1];
const data=new Map(),nodes=new Map();const node=()=>({textContent:'',className:'',innerHTML:'',outerHTML:'',value:'',classList:{remove(){},add(){}},setAttribute(){},querySelector(){return null},closest(){return null}}); const document={getElementById(id){if(!nodes.has(id))nodes.set(id,node());return nodes.get(id)},querySelector(){return null}};
const ctx=vm.createContext({document,localStorage:{getItem:k=>data.get(k)||null,setItem:(k,v)=>data.set(k,v)},setTimeout:()=>0,clearTimeout(){},confirm:()=>true,console,assert,crypto:require('crypto').webcrypto});
vm.runInContext(js,ctx);const run=code=>vm.runInContext(code,ctx);
assert.match(nodes.get('app').innerHTML,/Editar treino/);run(`assert.equal(stats().total,9);assert.equal(stats().saved,0);`);
// PT can optionally enable detailed fields and prescribe a new movement.
run(`edit('e1','sets','4');savePlan();assert.equal(fex('e1').sets,4);assert.equal(stats().total,10);toggleDetailed('e3',true);savePlan();assert.equal(stats().total,13);toggleDetailed('e3',false);savePlan();assert.equal(stats().total,10)`);
nodes.set('add-strength',{value:'Weighted Dips'});run(`addExercise('strength');const newId=allEx(draft).at(3).id;assert.equal(fex(newId,draft).name,'Weighted Dips');savePlan();assert.equal(stats().total,13);`);
// Required values, validation, zero bodyweight load, and save/edit with idempotent replacement.
function fakeSet(id,n,values,valid={}){const host=node(),error=node();host.querySelector=s=>s==='.error'?error:s.startsWith('[data-field=')?{value:String(values[s.match(/"(.*?)"/)[1]]??''),validity:{badInput:false,valid:valid[s.match(/"(.*?)"/)[1]]!==false}}:null;nodes.set('set-'+id+'-'+n,host);return {host,error}}
let t=fakeSet('e1',1,{reps:'',load:'0'});run(`saveSet('e1',1);assert.equal(resultCount(fex('e1')),0)`);assert.match(t.error.textContent,/Preenche/);
t=fakeSet('e1',1,{reps:'-1',load:'0'},{reps:false});run(`saveSet('e1',1);assert.equal(resultCount(fex('e1')),0)`);assert.match(t.error.textContent,/inválido/);
fakeSet('e1',1,{reps:'8',load:'0'});run(`saveSet('e1',1);assert.equal(recorded('e1')[1].values.reps,8);assert.equal(recorded('e1')[1].values.load,0);assert.equal(resultCount(fex('e1')),1);assert.equal(lockPlan(),true)`);
fakeSet('e1',1,{reps:'7',load:'2.5'});run(`saveSet('e1',1);assert.equal(resultCount(fex('e1')),1);assert.equal(recorded('e1')[1].values.load,2.5);assert.equal(recorded('e1')[1].values.reps,7)`);
fakeSet('e4',1,{seconds:'12',rpe:''});run(`saveSet('e4',1);assert.equal(recorded('e4')[1].values.seconds,12);assert.equal(recorded('e4')[1].values.rpe,undefined);`);
// Storage reload and PT report.
run(`assert.equal(load().results.e1[1].values.reps,7);assert.equal(load().results.e4[1].values.seconds,12);assert.match(renderReport(),/Repetições: <b>7/);assert(renderReport().includes("Tempo (s): <b>12"))`);
// Existing score and completion logic in isolated demo.
nodes.set('score',{value:'3 rounds'});run(`saveScore();assert.equal(state.score,'3 rounds')`);for(const [id,value] of Object.entries({difficulty:'Adequado',effort:'7',discomfort:'Não',comment:'Teste'}))nodes.set(id,{value});run(`complete();assert.equal(state.completion.effort,7);assert.equal(state.score,'3 rounds');assert.match(renderClient(),/Treino concluído/);assert.match(renderReport(),/Adequado/);saveSet('e1',1);assert.equal(recorded('e1')[1].values.reps,7);resetDemo();assert.equal(stats().saved,0);assert.equal(state.completion,null);assert.equal(state.workout.blocks[1].exercises[0].sets,3)`);
assert(!/\bfetch\(|\bsupabase\.|https:\/\/[^\s"']*supabase/.test(js));console.log('PASS: 20+ assertions — PT configuration, optional logging, add exercise, validation, numeric zero, editing, no duplicated sets, storage, isometry, optional effort, PT report, score, feedback, completion lock, reset, no Supabase calls.');
