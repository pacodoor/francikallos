// Defensive regression of the real candidate render functions. HTMLParser parses
// the markup; JS handlers are evaluated only in a local VM with harmless spies.
// This is not a browser or an end-to-end security certification.
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),assert=require('node:assert/strict'),{execFileSync}=require('node:child_process');
const src=fs.readFileSync(path.resolve(__dirname,'../../index.html'),'utf8');
const line=name=>{const x=src.match(new RegExp('function '+name+'\\([^\\n]*'));assert(x,name);return x[0]};
const segment=(a,b)=>{const i=src.indexOf(a),j=src.indexOf(b,i);assert(i>=0&&j>i,a);return src.slice(i,j)};
const htmlParser=`import json,sys\nfrom html.parser import HTMLParser\nclass P(HTMLParser):\n def __init__(self): super().__init__(convert_charrefs=True); self.tags=[]\n def handle_starttag(self,t,a): self.tags.append([t,a])\np=P();p.feed(sys.stdin.read());print(json.dumps(p.tags))`;
const parse=html=>JSON.parse(execFileSync(process.env.PYTHON||'python',['-c',htmlParser],{input:html,encoding:'utf8'})).map(([tag,attr])=>({tag,attr:Object.fromEntries(attr)}));
const probe=`QA \" ' \\ & <i data-qa-probe>\r\n\u2028\u2029`;
const expected='A QA <i data-qa-probe> & "';
let score=null;const out={innerHTML:''},calls=[];
const ctx=vm.createContext({S:{videos:[]},document:{getElementById:()=>out},_blockRegistry:{},latestClientScore:()=>score,scoreContextForBlock:()=>'',console,Date,submitScore:(...a)=>calls.push(a),editScore:(...a)=>calls.push(a),timerAction:(...a)=>calls.push(a),timerReset:(...a)=>calls.push(a),playVideo:(...a)=>calls.push(a),editVideo:(...a)=>calls.push(a),deleteVideo:(...a)=>calls.push(a),FC1_RELEASE_ENABLED:true});
vm.runInContext(['escapeHtml','jsStr','eventString','escAttr','validTimerType'].map(line).join('\n')+'\n'+segment('function renderVideos(){','async function saveVideo(){')+segment('function renderTimer(b){','function timerAction(')+segment('function clientScoreBlockHtml(b,w,client,scores){','function scoreContextForBlock('),ctx);
function inspect(html){const tags=parse(html);assert(!tags.some(x=>x.tag==='i'||Object.keys(x.attr).some(k=>k==='data-qa-probe'||k==='onerror')));return tags;}
function click(tags,match){const el=tags.find(x=>x.attr.onclick?.startsWith(match));assert(el,match);vm.runInContext(el.attr.onclick,ctx);return calls.at(-1)}
ctx.b={id:probe,name:expected,score_label:expected};ctx.w={id:probe+' W'};ctx.client={id:probe+' C'};
let tags=inspect(vm.runInContext('clientScoreBlockHtml(b,w,client,[])',ctx));
assert.equal(tags.find(t=>t.tag==='input').attr.id,'score-input-'+ctx.b.id); // HTMLParser preserves the literal attribute value.
assert.deepEqual(click(tags,'submitScore('),[ctx.b.id,ctx.w.id,ctx.client.id]);
score={id:probe+' S',value:expected};tags=inspect(vm.runInContext('clientScoreBlockHtml(b,w,client,[])',ctx));assert.deepEqual(click(tags,'editScore('),[ctx.b.id,ctx.w.id,score.id,ctx.client.id]);
ctx.b={...ctx.b,timer_type:'countdown',timer_duration:'2'};tags=inspect(vm.runInContext('renderTimer(b)',ctx));assert.deepEqual(click(tags,'timerAction('),[ctx.b.id,'start']);assert.deepEqual(click(tags,'timerReset('),[ctx.b.id]);
ctx.S.videos=[{id:probe,name:expected,type:'Demonstração',base_exercise:expected}];vm.runInContext('renderVideos()',ctx);tags=inspect(out.innerHTML);assert.deepEqual(click(tags,'playVideo('),[probe]);assert.deepEqual(click(tags,'editVideo('),[probe]);assert.deepEqual(click(tags,'deleteVideo('),[probe]);
// Validate the real FC1 load boundary with an invalid JSON plan, then a valid one.
const id='10000000-0000-4000-8000-000000000001',eid='10000000-0000-4000-8000-000000000002';
const plan={id:eid,name:expected,sets:2,rest:60,target:expected,note:expected,fields:['reps']};
const row={block_id:id,plan:[plan],logs:[]};let rows=[row];const scope=vm.createContext({FC1_RELEASE_ENABLED:true,console:{warn(){}},crypto:globalThis.crypto});vm.runInContext(segment('const FC1=(()=>{','FC1.configure(FC1.rpcAdapter())'),scope);scope.adapter={get:async()=>rows};scope.id=id;vm.runInContext('FC1.configure(adapter)',scope);
(async()=>{assert.equal(await vm.runInContext("FC1.load('pt',{})",scope),true);assert.equal(vm.runInContext('FC1.hasPlan(id)',scope),true);rows=[{...row,plan:[{...plan,sets:probe}]}];assert.equal(await vm.runInContext("FC1.load('pt',{})",scope),false);assert.equal(vm.runInContext('FC1.hasPlan(id)',scope),false);rows=[{...row,logs:[{exercise_id:eid,set_no:99,values:{reps:8}}]}];assert.equal(await vm.runInContext("FC1.load('pt',{})",scope),false);rows=[{...row,logs:[{exercise_id:eid,set_no:1,values:{reps:8}}]}];assert.equal(await vm.runInContext("FC1.load('pt',{})",scope),true);console.log('PASS quoted score/record buttons, timer arguments, video arguments, HTML parser, malformed plan/log rejection and valid plan');})().catch(e=>{console.error(e);process.exitCode=1});
