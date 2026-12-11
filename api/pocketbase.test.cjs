'use strict';
const {test,before,after}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),os=require('node:os'),path=require('node:path'),crypto=require('node:crypto'),{spawn,spawnSync}=require('node:child_process');
const root=path.resolve(__dirname,'..'),bin=path.join(root,'pocketbase/bin',process.platform==='win32'?'pocketbase.exe':'pocketbase');
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'autocatalog-pb-test-'));const port=18090,base=`http://127.0.0.1:${port}/api`;
let child,log='',admin,manager,client,superToken,serial=10000;
async function call(url,method='GET',body,token=admin?.accessToken){if(url==='/batch'&&body?.requests)body={...body,requests:body.requests.map(r=>({...r,url:r.url.startsWith('/api/')?r.url:'/api'+r.url}))};const r=await fetch(base+url,{method,headers:{'Content-Type':'application/json',...(token?{Authorization:'Bearer '+token}:{})},body:body===undefined?undefined:JSON.stringify(body)});const data=r.status===204?null:await r.json();return {status:r.status,data};}
const record=(kind,id='')=>`/collections/${kind}/records${id?'/'+id:''}`;
async function create(kind,body,token){const r=await call(record(kind),'POST',{legacyId:++serial,...body},token);assert.equal(r.status,200,JSON.stringify(r.data));return r.data;}
async function login(email,password){const r=await call('/auth/login','POST',{email,password},'');assert.equal(r.status,200,JSON.stringify(r.data));return r.data;}
async function list(kind,filter='',token){const r=await call(record(kind)+`?perPage=200&filter=${encodeURIComponent(filter)}`,'GET',undefined,token);assert.equal(r.status,200,JSON.stringify(r.data));return r.data.items;}
async function order(car,token=manager.accessToken){const customers=await list('customers','deletedAt=""',token);return create('orders',{number:'QA-'+(++serial),customer:customers[0].id,manager:manager.user.recordId,date:new Date().toISOString(),status:'draft'},token);}
async function item(o,car){return create('order_items',{order:o.id,car,priceMinor:100000,discountBasisPoints:1000},manager.accessToken);}
before(async()=>{
 assert.ok(fs.existsSync(bin),'Download pinned PocketBase first');
 const args=['--dir',dir,'--migrationsDir',path.join(root,'pocketbase/pb_migrations')];
 const password=crypto.randomBytes(30).toString('base64url');
 const init=spawnSync(bin,['superuser','upsert','test@autocatalog.local',password,...args],{encoding:'utf8',windowsHide:true});assert.equal(init.status,0,init.stderr||init.stdout);
 child=spawn(bin,['serve','--http',`127.0.0.1:${port}`,...args,'--hooksDir',path.join(root,'pocketbase/pb_hooks'),'--automigrate=false'],{windowsHide:true});
 child.stdout.on('data',x=>log+=x);child.stderr.on('data',x=>log+=x);
 for(let i=0;i<80;i++){try{if((await call('/__health','GET',undefined,'')).status===200)break;}catch(_){}await new Promise(r=>setTimeout(r,150));if(i===79)throw Error('PocketBase did not start: '+log);}
 admin=await login('admin@example.test','Admin123!');manager=await login('manager@example.test','Manager123!');
 superToken=(await call('/collections/_superusers/auth-with-password','POST',{identity:'test@autocatalog.local',password},'')).data.token;
});
after(async()=>{if(child){const stopped=new Promise(r=>child.once('exit',r));child.kill();await stopped;}const target=path.resolve(dir);assert.ok(target.startsWith(path.resolve(os.tmpdir())+path.sep+'autocatalog-pb-test-'));fs.rmSync(target,{recursive:true,force:true});});
test('real PocketBase schema has ten domain collections and only two demo accounts',async()=>{
 assert.equal((await list('users')).length,2);
 for(const k of ['users','manufacturers','categories','models','cars','customers','driver_licenses','orders','order_items','payments'])assert.equal((await call(record(k))).status,200,k);
});
test('registration fixes customer role; own contact can be created and edited',async()=>{
 let r=await call('/auth/register','POST',{name:'Проверка Клиента',email:'qa-client@example.test',password:'Client123!'},'');assert.equal(r.status,201,JSON.stringify(r.data));
 client=await login('qa-client@example.test','Client123!');assert.equal(client.user.role,'customer');
 const profile=await create('customers',{user:client.user.recordId,firstName:'Тестовый',lastName:'Клиент',email:'qa-client@example.test',phone:'+7 900 000-00-05'},client.accessToken);
 r=await call(record('customers',profile.id),'PATCH',{address:'Тестовый адрес'},client.accessToken);assert.equal(r.status,200,JSON.stringify(r.data));
 r=await call(record('customers',profile.id),'PATCH',{user:manager.user.recordId},client.accessToken);assert.ok([403,404].includes(r.status));
 assert.equal((await list('customers','',client.accessToken)).length,1);
 r=await call(record('users',client.user.recordId),'PATCH',{role:'administrator'},client.accessToken);assert.ok([403,404].includes(r.status));
});
test('catalog create update soft delete restore and physical delete are real SQLite operations',async()=>{
 const c=await create('categories',{name:'QA категория'},manager.accessToken);
 assert.equal((await call(record('categories',c.id),'PATCH',{description:'Изменение'},manager.accessToken)).status,200);
 assert.equal((await call(record('categories',c.id),'PATCH',{deletedAt:new Date().toISOString()},manager.accessToken)).status,200);
 assert.ok([403,404].includes((await call(record('categories',c.id),'PATCH',{deletedAt:''},manager.accessToken)).status));
 assert.equal((await call(record('categories',c.id),'PATCH',{deletedAt:''})).status,200);
 assert.equal((await call(record('categories',c.id),'PATCH',{deletedAt:new Date().toISOString()})).status,200);
 assert.equal((await call(record('categories',c.id),'DELETE')).status,204);
});
test('invalid form responds 422 and dependent deletion 409',async()=>{
 const cars=await list('cars');const invalid=await call(record('cars',cars[0].id),'PATCH',{vin:'BAD'},manager.accessToken);
 assert.equal(invalid.status,422,JSON.stringify(invalid.data));assert.ok(invalid.data.data.vin);
 const maker=(await list('manufacturers'))[0];assert.equal((await call(record('manufacturers',maker.id),'PATCH',{deletedAt:new Date().toISOString()},manager.accessToken)).status,409);
 const malformed=await call(record('users'),'POST',{legacyId:++serial,name:'Неверная почта',email:'invalid',password:'Manager123!',passwordConfirm:'Manager123!',role:'manager',active:true});
 assert.equal(malformed.status,422,JSON.stringify(malformed.data));assert.ok(malformed.data.data.email);
});
test('account CRUD protects self and last admin and revokes disabled users',async()=>{
 const account=await create('users',{name:'QA менеджер',email:'qa-manager@example.test',password:'Manager123!',passwordConfirm:'Manager123!',role:'manager',active:true,emailVisibility:true});
 const signed=await login('qa-manager@example.test','Manager123!');
 assert.equal((await call(record('users',account.id),'PATCH',{name:'Другой менеджер'})).status,200);
 assert.equal((await call(record('users',admin.user.recordId),'PATCH',{active:false})).status,409);
 assert.equal((await call(record('users',account.id),'PATCH',{active:false})).status,200);
 assert.equal((await call('/auth/me','GET',undefined,signed.accessToken)).status,401);
 assert.equal((await call('/auth/refresh','POST',{refreshToken:signed.refreshToken},'')).status,401);
 assert.equal((await call(record('users',account.id),'PATCH',{deletedAt:new Date().toISOString()})).status,200);
 assert.equal((await call(record('users',account.id),'PATCH',{deletedAt:'',active:true})).status,200);
 assert.equal((await call(record('users',account.id),'PATCH',{deletedAt:new Date().toISOString(),active:false})).status,200);
 assert.equal((await call(record('users',account.id),'DELETE')).status,204);
});
test('refresh rotates token and logout invalidates access',async()=>{
 const first=await login('qa-client@example.test','Client123!');let r=await call('/auth/refresh','POST',{refreshToken:first.refreshToken},'');assert.equal(r.status,200);
 assert.equal((await call('/auth/refresh','POST',{refreshToken:first.refreshToken},'')).status,401);
 assert.equal((await call('/auth/logout','POST',{refreshToken:r.data.refreshToken},'')).status,204);
 assert.equal((await call('/auth/me','GET',undefined,r.data.accessToken)).status,401);
});
test('batch creates order with items atomically and rolls back malformed child',async()=>{
 const car=(await list('cars'))[0];const customer=(await list('customers'))[0];const id=crypto.randomBytes(8).toString('hex').slice(0,15);
 const before=(await list('orders')).length;
 const r=await call('/batch','POST',{requests:[{method:'POST',url:record('orders'),body:{id,legacyId:++serial,number:'QA-batch-'+serial,customer:customer.id,manager:manager.user.recordId,status:'draft',date:new Date().toISOString()}},{method:'POST',url:record('order_items'),body:{legacyId:++serial,order:id,car:'invalid',priceMinor:100,discountBasisPoints:0}}]},manager.accessToken);
 assert.ok(r.status>=400,JSON.stringify(r.data));assert.equal((await list('orders')).length,before);
 assert.ok(r.data.data.requests['1'], 'The child failed after the valid parent had been created inside the rolled-back transaction');
 const validId=crypto.randomBytes(8).toString('hex').slice(0,15);
 const success=await call('/batch','POST',{requests:[
  {method:'POST',url:record('orders'),body:{id:validId,legacyId:++serial,number:'QA-valid-'+serial,customer:customer.id,manager:manager.user.recordId,status:'draft',date:new Date().toISOString()}},
  {method:'POST',url:record('order_items'),body:{legacyId:++serial,order:validId,car:car.id,priceMinor:100,discountBasisPoints:0}}
 ]},manager.accessToken);
 assert.equal(success.status,200,JSON.stringify(success.data));assert.equal((await list('order_items',`order="${validId}"`)).length,1);
});
test('reservation and completion are enforced server-side including simultaneous requests',async()=>{
 const car=(await list('cars'))[0];const a=await order(),b=await order();await item(a,car.id);await item(b,car.id);
 const results=await Promise.all([a,b].map(o=>call(record('orders',o.id),'PATCH',{status:'agreed'},manager.accessToken)));
 assert.deepEqual(results.map(r=>r.status).sort(),[200,409]);
 const agreed=results[0].status===200?a:b;
 assert.equal((await call(record('orders',agreed.id),'PATCH',{status:'completed'},manager.accessToken)).status,409);
 let r=await call(record('payments'),'POST',{legacyId:++serial,order:agreed.id,amountMinor:90001,date:new Date().toISOString(),method:'card',status:'confirmed'},manager.accessToken);assert.equal(r.status,422,JSON.stringify(r.data));
 await create('payments',{order:agreed.id,amountMinor:90000,date:new Date().toISOString(),method:'card',status:'confirmed'},manager.accessToken);
 assert.equal((await call(record('orders',agreed.id),'PATCH',{status:'completed'},manager.accessToken)).status,200);
});
test('server filtering pagination and role isolation are enforced by native API',async()=>{
 const cars=await list('cars');const car=cars[0];const filter=`year=${car.year} && price>=${car.price} && manufacturer="${car.manufacturer}" && vin~"${car.vin.slice(0,5)}"`;
 const r=await call(record('cars')+`?filter=${encodeURIComponent(filter)}&sort=-price&page=1&perPage=1`);assert.equal(r.status,200);assert.equal(r.data.items.length,1);assert.equal(r.data.perPage,1);
 const customer=await login('qa-client@example.test','Client123!');assert.equal((await list('orders','',customer.accessToken)).length,0);
 assert.ok([403,404].includes((await call(record('users',admin.user.recordId),'GET',undefined,customer.accessToken)).status));
 const denied=await call(record('categories'),'POST',{name:'Запрещено',legacyId:++serial},customer.accessToken);
 assert.ok([400,403].includes(denied.status),JSON.stringify(denied.data));
 assert.equal((await list('categories','name="Запрещено"')).length,0);
});
test('a genuinely expired PocketBase access token is replaced using the refresh session',async()=>{
 const config=(await call('/collections/users','GET',undefined,superToken)).data;
 try{
  const short=await call('/collections/users','PATCH',{authToken:{duration:10}},superToken);assert.equal(short.status,200,JSON.stringify(short.data));
  const session=await login('qa-client@example.test','Client123!');
  await new Promise(r=>setTimeout(r,10500));
  assert.equal((await call('/auth/me','GET',undefined,session.accessToken)).status,401);
  await call('/collections/users','PATCH',{authToken:{duration:config.authToken.duration}},superToken);
  const renewed=await call('/auth/refresh','POST',{refreshToken:session.refreshToken},'');assert.equal(renewed.status,200,JSON.stringify(renewed.data));
  assert.equal((await call('/auth/me','GET',undefined,renewed.data.accessToken)).status,200);
 }finally{await call('/collections/users','PATCH',{authToken:{duration:config.authToken.duration}},superToken);}
});
