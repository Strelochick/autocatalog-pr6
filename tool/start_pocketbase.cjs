'use strict';
// Process launcher only: PocketBase itself exposes all HTTP APIs and SQLite.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto'),{spawn,spawnSync}=require('node:child_process');
const root=path.resolve(__dirname,'../pocketbase'),data=process.env.PB_DATA_DIR||path.join(root,'pb_data');
const binary=path.join(root,'bin',process.platform==='win32'?'pocketbase.exe':'pocketbase');
if(!fs.existsSync(binary))throw Error('Run node tool/download_pocketbase.cjs first');
fs.mkdirSync(data,{recursive:true});
const accountFile=path.join(data,'local-superuser.json');
if(!fs.existsSync(accountFile)){
 const account={email:'owner@autocatalog.local',password:crypto.randomBytes(32).toString('base64url')};
 const r=spawnSync(binary,['superuser','upsert',account.email,account.password,'--dir',data,'--migrationsDir',path.join(root,'pb_migrations')],{encoding:'utf8',windowsHide:true});
 if(r.status!==0){console.error(r.stderr||r.stdout);process.exit(1);}
 fs.writeFileSync(accountFile,JSON.stringify(account),{mode:0o600});
}
const port=process.env.PORT||'8090';
const child=spawn(binary,['serve','--http',`${process.env.HOST||'127.0.0.1'}:${port}`,'--dir',data,'--migrationsDir',path.join(root,'pb_migrations'),'--hooksDir',path.join(root,'pb_hooks'),'--origins',process.env.CORS_ORIGIN||'http://localhost:5555','--automigrate=false'],{stdio:'inherit',windowsHide:true});
for(const signal of ['SIGTERM','SIGINT'])process.on(signal,()=>child.kill(signal));
child.on('exit',code=>{process.exitCode=code||0;});
