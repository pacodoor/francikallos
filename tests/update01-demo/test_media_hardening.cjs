// Synthetic checks of URL and HTML escaping; no real media requests.
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),assert=require('node:assert/strict');
const s=fs.readFileSync(path.resolve(__dirname,'../../index.html'),'utf8');
const ctx=vm.createContext({URL,location:{origin:'https://test.example.invalid',pathname:'/index.html'}});
const fun=s.slice(s.indexOf('function safeMediaUrl('),s.indexOf('//  PT AUTH'));
const esc=s.match(/function escapeHtml\(s\)\{[^\n]*\}/)[0];
vm.runInContext(fun+'\n'+esc,ctx);
const check=(fn,arg)=>{ctx.arg=arg;return vm.runInContext(fn+'(arg)',ctx)};
for(const url of ['javascript:alert(1)','data:text/html;base64,PGgxPg==','data:image/svg+xml;base64,PHN2Zz4=','file:///etc/passwd','http://external.example.invalid/x.gif','https://user:password@external.example.invalid/x.gif'])assert.equal(check('safeMediaUrl',url),'');
assert.equal(check('safeMediaUrl','/gifs/movement.gif'),'https://test.example.invalid/gifs/movement.gif');
assert.equal(check('safeMediaUrl','https://drive.google.com/file/d/GIF_TEST_123/view'),'https://lh3.googleusercontent.com/d/GIF_TEST_123');
assert.equal(check('safeMediaUrl','data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7'),'data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7');
assert.equal(check('safeYouTubeId','https://youtu.be/ABCDEFGHIJK'),'ABCDEFGHIJK');
assert.equal(check('safeYouTubeId','https://www.youtube.com/watch?x=y&v=ABCDEFGHIJK'),'ABCDEFGHIJK');
assert.equal(check('safeYouTubeId','https://fake.example.invalid/youtube.com/watch?v=ABCDEFGHIJK'),null);
assert.equal(check('safeYouTubeId','https://youtube.com.evil.example.invalid/watch?v=ABCDEFGHIJK'),null);
assert.equal(check('safeDriveMediaId','https://lh3.googleusercontent.com/d/GIF_TEST_123'),'GIF_TEST_123');
assert.equal(check('safeDriveMediaId','https://evil.example.invalid/drive.google.com/file/d/GIF_TEST_123'),null);
assert.equal(check('escapeHtml',"<img src=x onerror='alert(1)' title=\"x\">"),'&lt;img src=x onerror=&#39;alert(1)&#39; title=&quot;x&quot;&gt;');
console.log('PASS safe HTTPS, local GIF, raster data, exact YouTube/Drive hosts, blocked dangerous schemes, escaped markup');

for (const path of ['open?id=DEMO_1','uc?export=view&id=DEMO_1']) {
  assert.equal(check('safeMediaUrl','https://drive.google.com/'+path),'https://lh3.googleusercontent.com/d/DEMO_1');
}
assert.equal(check('safeMediaUrl','https://drive.google.com/open?id=not%20an%20id'),'');
