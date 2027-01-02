// Test the actual render functions, using only malicious-looking synthetic strings.
const fs=require("node:fs"),path=require("node:path"),vm=require("node:vm"),assert=require("node:assert/strict");
const s=fs.readFileSync(path.resolve(__dirname,"../../index.html"),"utf8");
const ctx=vm.createContext({_blockRegistry:{},Date});
const segment=(a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);assert(i>=0&&j>i);return s.slice(i,j)};
vm.runInContext(s.match(/function escapeHtml\(s\)\{[^\n]*\}/)[0]+ "\n"+
  s.match(/function jsStr\(s\)\{[^\n]*\}/)[0]+ "\n"+
  s.match(/function eventString\(value\)\{[^\n]*\}/)[0]+ "\n"+
  s.match(/function escAttr\(s\)\{[^\n]*\}/)[0]+"\n"+
  segment("function validTimerType(t)","function timerLabel(b)")+
  segment("function renderTimerConfig(id,data={}){","function onTimerTypeChange")+
  segment("function renderTimer(b){","function timerAction(")+
  segment("function scoreRow(s,label){","\n  let html="),ctx);
const bad='<img src=x onerror="alert(1)">';
const b={id:"10000000-0000-4000-8000-000000000001",timer_type:"tabata",timer_work:bad,timer_rest:bad,timer_rounds:bad};
ctx.b=b;ctx.bad=bad;
for(const t of ["amrap","emom","tabata","countdown","hiit"]){
  ctx.b={...b,timer_type:t,timer_duration:bad,timer_interval:bad};
  const form=vm.runInContext("renderTimerConfig('blk1',b)",ctx);
  assert(!form.includes(bad));assert(form.includes("&lt;img"));assert(!form.includes('onerror="alert(1)"'));
  const timer=vm.runInContext("renderTimer(b)",ctx);
  assert(!timer.includes(bad));assert(!timer.includes('onerror="alert(1)"'));
}
ctx.b={...b,timer_type:bad};assert.equal(vm.runInContext("renderTimer(b)",ctx),"");
ctx.b={...b,timer_work:"20",timer_rest:"10",timer_rounds:"8"};assert(vm.runInContext("renderTimer(b)",ctx).includes("Round 0 / 8"));
const score=vm.runInContext("scoreRow({id:b.id,value:bad,recorded_at:'2027-01-01'},bad)",ctx);
assert(!score.includes(bad));assert.equal((score.match(/&lt;img/g)||[]).length,2);
assert(s.includes("w.duration?'· '+escapeHtml(w.duration)+' min':''"));
for(const m of s.matchAll(/<script(?:\s[^>]*)?>([\s\S]*?)<\/script>/gi))new vm.Script(m[1]);
console.log("PASS timer configuration attributes, timer labels/rounds, workout duration, manual score label and value; valid timer preserved");
