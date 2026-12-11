'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto'),{execFileSync}=require('node:child_process');
const version='0.40.6';
async function download(){
 const platform=process.platform==='win32'?'windows':process.platform==='linux'?'linux':null;
 if(!platform||process.arch!=='x64')throw Error('Use PocketBase 0.40.6 for your OS and architecture.');
 const root=path.resolve(__dirname,'../pocketbase/bin');fs.mkdirSync(root,{recursive:true});
 const binary=path.join(root,platform==='windows'?'pocketbase.exe':'pocketbase');if(fs.existsSync(binary)){console.log('PocketBase executable ready');return binary;}
 const filename=`pocketbase_${version}_${platform}_amd64.zip`;
 const base=`https://github.com/pocketbase/pocketbase/releases/download/v${version}/`;
 const [archive,checksums]=await Promise.all([fetch(base+filename),fetch(base+'checksums.txt')]);
 if(!archive.ok||!checksums.ok)throw Error('Cannot download pinned PocketBase release');
 const bytes=Buffer.from(await archive.arrayBuffer());const sums=await checksums.text();
 const expected=sums.split(/\r?\n/).find(s=>s.trim().endsWith(filename))?.trim().split(/\s+/)[0];
 if(!expected||crypto.createHash('sha256').update(bytes).digest('hex')!==expected)throw Error('PocketBase checksum mismatch');
 const zip=path.join(root,'download.zip');fs.writeFileSync(zip,bytes);
 if(platform==='linux'){execFileSync('unzip',['-o',zip,'-d',root]);fs.chmodSync(binary,0o755);}
 else{execFileSync('powershell',['-NoProfile','-Command',`Expand-Archive -LiteralPath '${zip.replaceAll("'","''")}' -DestinationPath '${root.replaceAll("'","''")}' -Force`],{windowsHide:true});}
 fs.unlinkSync(zip);return binary;
}
module.exports={download};if(require.main===module)download().catch(e=>{console.error(e.message);process.exitCode=1;});
