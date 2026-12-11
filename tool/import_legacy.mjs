import fs from 'node:fs';
import crypto from 'node:crypto';
const base=process.argv[2]||'http://127.0.0.1:8090/api';
const input=process.argv[3]||'api/data/catalog.json';
const source=JSON.parse(fs.readFileSync(input,'utf8'));
const catalog=source.entities||source;
const id=(kind,value)=>crypto.createHash('sha256').update(`${kind}/${value}`).digest('hex').slice(0,15);
let admin,manager,serial=500000000;
async function call(url,method='GET',body,token=admin?.accessToken){if(url==='/batch'&&body?.requests)body={...body,requests:body.requests.map(r=>({...r,url:r.url.startsWith('/api/')?r.url:'/api'+r.url}))};const r=await fetch(base+url,{method,headers:{'Content-Type':'application/json',...(token?{Authorization:`Bearer ${token}`}:{})},body:body===undefined?undefined:JSON.stringify(body)});const data=r.status===204?null:await r.json();if(!r.ok)throw Error(`${method} ${url}: ${r.status} ${JSON.stringify(data)}`);return data;}
const path=(kind,value)=>`/collections/${kind}/records${value?'/'+value:''}`;
async function list(kind,filter){return (await call(path(kind)+'?perPage=200&filter='+encodeURIComponent(filter))).items;}
async function upsert(kind,legacy,data){const old=(await list(kind,`legacyId=${Number(legacy)}`))[0];return call(path(kind,old?.id),old?'PATCH':'POST',{...data,legacyId:Number(legacy),...(old?{}:{id:id(kind,legacy)})});}
try{
 admin=await call('/auth/login','POST',{email:'admin@example.test',password:'Admin123!'});
 manager=await call('/auth/login','POST',{email:'manager@example.test',password:'Manager123!'});
 for(const kind of ['manufacturers','categories','models','cars','customers'])for(const old of catalog[kind]||[]){
  const data={...old};delete data.id;delete data.deletedAt;delete data.userId;
  if(kind==='models'){data.manufacturer=id('manufacturers',old.manufacturerId);data.categories=old.categoryIds.map(i=>id('categories',i));delete data.manufacturerId;delete data.categoryIds;data.productionEndYear??=0;}
  if(kind==='cars'){data.manufacturer=id('manufacturers',old.manufacturerId);data.carModel=id('models',old.modelId);delete data.manufacturerId;delete data.modelId;}
  const license=data.driverLicense;delete data.driverLicense;
  const saved=await upsert(kind,old.id,data);
  if(kind==='customers'){
   const existing=await list('driver_licenses',`customer="${saved.id}"`);
   if(license){const l={...license,customer:saved.id};delete l.id;delete l.customerId;await upsert('driver_licenses',old.id,l);}
   else for(const l of existing)await call(path('driver_licenses',l.id),'DELETE');
  }
 }
 const sales=source.sales||{orders:[],items:[],payments:[]};
 for(const old of sales.orders){
  let order=(await list('orders',`legacyUuid="${old.id}"`))[0];
  if(!order){
   const orderId=id('orders',old.id),items=sales.items.filter(i=>i.order===old.id);
   const requests=[{method:'POST',url:path('orders'),body:{id:orderId,legacyId:++serial,legacyUuid:old.id,number:old.number,customer:id('customers',old.customer),manager:manager.user.recordId,date:new Date(old.date).toISOString(),status:'draft',comment:old.comment||''}},
    ...items.map(i=>({method:'POST',url:path('order_items'),body:{id:id('order_items',i.id),legacyId:++serial,order:orderId,car:id('cars',i.car),priceMinor:i.priceMinor,discountBasisPoints:i.discountBasisPoints,deletedAt:i.deletedAt||''}}))];
   order=(await call('/batch','POST',{requests},manager.accessToken))[0].body;
  }
  if(['agreed','completed'].includes(old.status)&&order.status==='draft')order=await call(path('orders',order.id),'PATCH',{status:'agreed'},manager.accessToken);
  for(const p of sales.payments.filter(p=>p.order===old.id)){
   const recordId=id('payments',p.id);const found=(await list('payments',`id="${recordId}"`))[0];
   if(!found)await call(path('payments'),'POST',{id:recordId,legacyId:++serial,order:order.id,amountMinor:p.amountMinor,date:new Date(p.date).toISOString(),method:p.method,status:p.status,comment:p.comment||'',deletedAt:p.deletedAt||''},manager.accessToken);
  }
  if(old.status!==order.status&&old.status!=='draft')await call(path('orders',order.id),'PATCH',{status:old.status},manager.accessToken);
  if(old.deletedAt)await call(path('orders',order.id),'PATCH',{deletedAt:old.deletedAt});
 }
 // Apply deletions after relations and records have been migrated.
 for(const kind of ['cars','models','categories','manufacturers','customers'])for(const row of catalog[kind]||[])if(row.deletedAt)await call(path(kind,id(kind,row.id)),'PATCH',{deletedAt:row.deletedAt});
 console.log('Migration complete:',Object.fromEntries(Object.entries(catalog).filter(([,v])=>Array.isArray(v)).map(([k,v])=>[k,v.length])),'orders:',sales.orders.length);
}finally{for(const session of [manager,admin])if(session)await call('/auth/logout','POST',{refreshToken:session.refreshToken});}
