const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),os=require('node:os'),path=require('node:path');
const {createWebServer}=require('./serve_web');
test('release server: deep links, query, subdirectory, MIME and missing assets',async t=>{
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'autocatalog-spa-'));
 fs.writeFileSync(path.join(root,'index.html'),'<base href="/catalog/">');fs.writeFileSync(path.join(root,'main.dart.mjs'),'export const ok=true;');
 const server=createWebServer(root,'/catalog/');await new Promise(r=>server.listen(0,'127.0.0.1',r));
 t.after(()=>new Promise(r=>server.close(r)));
 const base=`http://127.0.0.1:${server.address().port}`;
 for(const url of ['/catalog/','/catalog/cars/1?search=BMW','/catalog/admin/users']){const r=await fetch(base+url);assert.equal(r.status,200);assert.match(await r.text(),/base href/);}
 assert.equal((await fetch(base+'/cars')).status,404);
 assert.equal((await fetch(base+'/catalog/missing.js')).status,404);
 assert.match((await fetch(base+'/catalog/main.dart.mjs')).headers.get('content-type'),/javascript/);
 assert.equal((await fetch(base+'/catalog/%zz')).status,400);
});
