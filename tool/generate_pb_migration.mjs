import fs from 'node:fs';
import crypto from 'node:crypto';
import {collections} from '../pocketbase/schema.mjs';
const signed='@request.auth.id != "" && @request.auth.active = true && @request.auth.deletedAt = ""';
const staff=`${signed} && (@request.auth.role = "manager" || @request.auth.role = "administrator")`;
const admin=`${signed} && @request.auth.role = "administrator"`;
const manager=`${signed} && @request.auth.role = "manager"`;
for(const c of collections){
 if(['manufacturers','categories','models','cars'].includes(c.name))c.listRule=c.viewRule=`${signed} && (deletedAt = "" || @request.auth.role = "administrator")`;
 if(c.name!=='users')c.updateRule=staff;
 if(['orders','order_items','payments'].includes(c.name)){c.createRule=manager;c.updateRule=`${staff}`;}
 if(c.name==='orders')c.fields.push({name:'legacyUuid',type:'text',max:40});
 if(c.name==='customers'){
  c.createRule=`${staff} || (${signed} && @request.auth.role = "customer" && @request.body.user = @request.auth.id && @request.body.deletedAt:isset = false)`;
  c.updateRule=`${staff} || (${signed} && user = @request.auth.id && deletedAt = "" && @request.body.user:changed = false && @request.body.legacyId:changed = false && @request.body.deletedAt:changed = false)`;
 }
 if(c.name==='driver_licenses'){c.deleteRule=staff;c.fields.find(f=>f.name==='number').max=30;}
 if(c.name==='users'){c.authToken.duration=300;c.fields.find(f=>f.name==='name').max=80;}
}
collections.push({name:'refresh_sessions',type:'base',fields:[
 {name:'user',type:'relation',collectionId:collections[0].id,required:true,maxSelect:1,cascadeDelete:true},
 {name:'refreshHash',type:'text',required:true,max:64},
 {name:'expiresAt',type:'date',required:true}],
 listRule:null,viewRule:null,createRule:null,updateRule:null,deleteRule:null,
 indexes:['CREATE UNIQUE INDEX idx_refresh_hash ON refresh_sessions (refreshHash)']});
fs.writeFileSync('pocketbase/collections.json',JSON.stringify(collections,null,2));
const seed=JSON.parse(fs.readFileSync('api/seed.json','utf8'));
const recordId=(kind,id)=>crypto.createHash('sha256').update(`${kind}/${id}`).digest('hex').slice(0,15);
const records=[];
for(const [id,role,email,password,name] of [[2,'manager','manager@example.test','Manager123!','Менеджер AutoCatalog'],[3,'administrator','admin@example.test','Admin123!','Администратор AutoCatalog']])records.push({kind:'users',data:{id:recordId('users',id),legacyId:id,name,email,password,passwordConfirm:password,role,active:true,verified:true,emailVisibility:true}});
for(const kind of ['manufacturers','categories','models','cars','customers'])for(const old of seed[kind]){
 const data={...old,id:recordId(kind,old.id),legacyId:old.id};delete data.deletedAt;
 if(kind==='models'){data.manufacturer=recordId('manufacturers',old.manufacturerId);data.categories=old.categoryIds.map(id=>recordId('categories',id));delete data.manufacturerId;delete data.categoryIds;data.productionEndYear??=0;}
 if(kind==='cars'){data.manufacturer=recordId('manufacturers',old.manufacturerId);data.carModel=recordId('models',old.modelId);delete data.manufacturerId;delete data.modelId;}
 const license=data.driverLicense;delete data.driverLicense;delete data.userId;
 records.push({kind,data});
 if(license)records.push({kind:'driver_licenses',data:{...license,id:recordId('driver_licenses',old.id),legacyId:old.id,customer:data.id,customerId:undefined}});
}
const file=`// Generated schema and public fictional demo data. Real data is backed up and imported separately.\nmigrate((app) => {\n const schema=${JSON.stringify(collections)}; const ids={}; for(const c of schema){try{ids[c.id]=app.findCollectionByNameOrId(c.name).id;}catch(_){ids[c.id]=c.id;}} for(const c of schema){c.id=ids[c.id];for(const f of c.fields)if(f.type==="relation")f.collectionId=ids[f.collectionId]||f.collectionId;} app.importCollections(schema, false);\n const settings=app.settings(); settings.batch.enabled=true; settings.batch.maxRequests=150; app.save(settings);\n const seed=${JSON.stringify(records)};\n for(const entry of seed){const record=new Record(app.findCollectionByNameOrId(entry.kind));record.load(entry.data);app.save(record);}\n});\n`;
fs.writeFileSync('pocketbase/pb_migrations/1796930000_autocatalog.js',file);
console.log('Generated',collections.length,'collections and',records.length,'seed records; only manager and admin accounts.');
