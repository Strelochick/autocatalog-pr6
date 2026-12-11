// Dependency-free release server; optional mount path supports subdirectory checks.
'use strict';
const http = require('node:http'), fs = require('node:fs'), path = require('node:path');
const types = {'.html':'text/html; charset=utf-8','.js':'text/javascript','.mjs':'text/javascript','.json':'application/json','.wasm':'application/wasm','.png':'image/png','.jpg':'image/jpeg','.svg':'image/svg+xml','.ttf':'font/ttf','.woff2':'font/woff2'};
function createWebServer(root, mount='/') {
  root = path.resolve(root);
  if (!mount.startsWith('/') || !mount.endsWith('/')) throw Error('Mount must start and end with /');
  return http.createServer((req,res) => {
    let pathname;
    try { pathname = decodeURIComponent(new URL(req.url,'http://localhost').pathname); }
    catch { res.writeHead(400);res.end();return; }
    if (!pathname.startsWith(mount)) { res.writeHead(404);res.end();return; }
    const relative=pathname.slice(mount.length);
    let target=path.resolve(root,relative);
    if (target!==root && !target.startsWith(root+path.sep)) { res.writeHead(403);res.end();return; }
    if (!fs.existsSync(target) || fs.statSync(target).isDirectory()) {
      if (path.extname(relative)) { res.writeHead(404);res.end();return; }
      target=path.join(root,'index.html');
    }
    if (!fs.existsSync(target)) { res.writeHead(404);res.end();return; }
    res.writeHead(200,{'Content-Type':types[path.extname(target)] || 'application/octet-stream','Cache-Control':'no-store'});
    fs.createReadStream(target).pipe(res);
  });
}
if (require.main===module) {
  const port=Number(process.argv[2] || 5555), root=process.argv[3] || path.join(__dirname,'../build/web'), mount=process.argv[4] || '/';
  createWebServer(root,mount).listen(port,'127.0.0.1',()=>console.log(`AutoCatalog http://localhost:${port}${mount}`));
}
module.exports={createWebServer};
