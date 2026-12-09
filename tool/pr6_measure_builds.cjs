// Reproduce paired measurements; restores optimized pubspec even on failure.
const fs=require('node:fs'),cp=require('node:child_process'),path=require('node:path');
const root=path.resolve(__dirname,'..'),pub=path.join(root,'pubspec.yaml'),log=path.join(root,'docs/pr6/measurements');
let optimized=fs.readFileSync(pub,'utf8').replace(/\r\n/g,'\n');
if(!optimized.includes('cupertino_icons:')) optimized=optimized.replace('dependencies:\n','dependencies:\n  cupertino_icons: ^1.0.8\n');
optimized=optimized.replace('        - asset: assets/fonts/Roboto-Medium.ttf\n          weight: 500\n','');
const baseline=optimized.replace('        - asset: assets/fonts/Roboto-Bold.ttf','        - asset: assets/fonts/Roboto-Medium.ttf\n          weight: 500\n        - asset: assets/fonts/Roboto-Bold.ttf');
function flutter(args,file){const r=cp.spawnSync('C:/flutter/bin/cache/dart-sdk/bin/dart.exe',['--packages=C:/flutter/packages/flutter_tools/.dart_tool/package_config.json','C:/flutter/bin/cache/flutter_tools.snapshot',...args],{cwd:root,encoding:'utf8',maxBuffer:10*1024*1024});fs.writeFileSync(path.join(log,file),`${r.stdout||''}${r.stderr||''}\nexitCode=${r.status}\n`);if(r.status!==0) throw Error(`Flutter failed, see ${file}`);}
try {
 for(const [stage,content] of (process.argv.includes('--before-only')?[['before',baseline]]:[['before',baseline],['after',optimized]])){
  fs.writeFileSync(pub,content);flutter(['pub','get'],`pub-get-${stage}.txt`);
  for(const variant of ['js','wasm']){
   const args=['build','web','--release','--no-web-resources-cdn','--dart-define=API_BASE_URL=http://localhost:8080/api','--output',`C:/flutter-builds/pr6-${stage}-${variant}`];
   if(variant==='wasm')args.push('--wasm');else args.push('--no-wasm-dry-run');
   console.log(`Building ${stage}-${variant}`);flutter(args,`build-${stage}-${variant}.txt`);
   const dest=`C:/flutter-builds/pr6-${stage}-${variant}`;fs.copyFileSync(path.join(dest,'index.html'),path.join(dest,'404.html'));fs.writeFileSync(path.join(dest,'.nojekyll'),'');
  }
 }
} finally {fs.writeFileSync(pub,optimized);}
