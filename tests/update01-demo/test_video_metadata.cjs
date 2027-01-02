// Regression test: candidate video metadata is escaped before rendering HTML.
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const path=require('node:path');
const s=fs.readFileSync(path.resolve(__dirname,'../../index.html'),'utf8');
for(const m of s.matchAll(/<script(?:\s[^>]*)?>([\s\S]*?)<\/script>/gi)) new vm.Script(m[1]);
const escape=['escapeHtml','jsStr','eventString'].map(name=>s.match(new RegExp('function '+name+'\\([^\\n]*'))[0]).join('\n');
const video=s.slice(s.indexOf('function renderVideos(){'),s.indexOf('async function saveVideo(){'));
const el={innerHTML:''};
const bad='<img src=x onerror="alert(1)">';
const ctx={S:{videos:[{id:'00000000-0000-4000-8000-000000000001',name:bad,type:bad,base_exercise:bad}]},document:{getElementById:()=>el}};
vm.runInNewContext(escape+'\n'+video+'\nrenderVideos()',ctx);
assert(!el.innerHTML.includes(bad));
assert.equal((el.innerHTML.match(/&lt;img src=x onerror=&quot;alert\(1\)&quot;&gt;/g)||[]).length,3);
console.log('PASS video metadata escaping and JS syntax');

