'use strict';
const {test,before,after} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {createApi} = require('../mock-server');
let server, base, temp, dataFile, authFile, adminToken;
before(async()=>{
  temp=fs.mkdtempSync(path.join(os.tmpdir(),'autocatalog-api-')); dataFile=path.join(temp,'catalog.json');authFile=path.join(temp,'auth.json');
  server=createApi({dataFile,authFile,ttlSeconds:60,log:()=>{}});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve)); base=`http://127.0.0.1:${server.address().port}/api`;
  const login=await request('/auth/login','POST',{email:'admin@example.test',password:'Admin123!'});assert.equal(login.status,200);adminToken=login.data.accessToken;
});
after(async()=>{ await new Promise(resolve=>server.close(resolve)); fs.rmSync(temp,{recursive:true,force:true}); });
async function request(resource,method='GET',data,headers={}) {
  const response=await fetch(base+resource,{method,headers:{...(data ? {'Content-Type':'application/json'} : {}),...(adminToken ? {Authorization:`Bearer ${adminToken}`} : {}),...headers},body:data ? JSON.stringify(data) : undefined});
  const text=await response.text(); return {status:response.status,headers:response.headers,data:text ? JSON.parse(text) : null};
}
test('registration is public but always assigns the least-privileged role',async()=>{
  const missing=await request('/auth/register','POST',{email:'new@example.test',name:'New User',password:'weak',role:'administrator'},{Authorization:''});
  assert.equal(missing.status,422);assert.ok(missing.data.errors.password);
  const created=await request('/auth/register','POST',{email:'new@example.test',name:'New User',password:'Strong123!',role:'administrator'},{Authorization:''});
  assert.equal(created.status,201);assert.equal(created.data.user.role,'customer');assert.equal('password' in created.data.user,false);
});
test('login, me, refresh rotation and logout follow the auth contract',async()=>{
  const bad=await request('/auth/login','POST',{email:'admin@example.test',password:'wrong'},{Authorization:''});assert.equal(bad.status,401);
  const login=await request('/auth/login','POST',{email:'client@example.test',password:'Client123!'},{Authorization:''});assert.equal(login.status,200);
  assert.equal((await request('/auth/me','GET',undefined,{Authorization:`Bearer ${login.data.accessToken}`})).data.user.role,'customer');
  const refreshed=await request('/auth/refresh','POST',{refreshToken:login.data.refreshToken},{Authorization:''});assert.equal(refreshed.status,200);
  assert.equal((await request('/auth/refresh','POST',{refreshToken:login.data.refreshToken},{Authorization:''})).status,401);
  assert.equal((await request('/auth/logout','POST',{refreshToken:refreshed.data.refreshToken},{Authorization:''})).status,204);
  assert.equal((await request('/auth/me','GET',undefined,{Authorization:`Bearer ${refreshed.data.accessToken}`})).status,401);
});
test('server enforces role permissions even when a client changes its cached role',async()=>{
  const customer=(await request('/auth/login','POST',{email:'client@example.test',password:'Client123!'},{Authorization:''})).data;
  const auth={Authorization:`Bearer ${customer.accessToken}`};
  assert.equal((await request('/cars?size=10','GET',undefined,auth)).status,200);
  assert.equal((await request('/customers','GET',undefined,auth)).status,403);
  assert.equal((await request('/categories','POST',{name:'forbidden'},auth)).status,403);
  const manager=(await request('/auth/login','POST',{email:'manager@example.test',password:'Manager123!'},{Authorization:''})).data;
  const created=await request('/categories','POST',{name:'manager-category'},{Authorization:`Bearer ${manager.accessToken}`});
  assert.equal(created.status,201);
  assert.equal((await request('/overview','GET',undefined,{Authorization:`Bearer ${manager.accessToken}`})).status,403);
  assert.equal((await request(`/categories/${created.data.id}?hard=true`,'DELETE',undefined,{Authorization:`Bearer ${manager.accessToken}`})).status,403);
  assert.equal((await request('/auth/users','GET',undefined,{Authorization:`Bearer ${manager.accessToken}`})).status,403);
  const soft=(await request('/categories','POST',{name:'soft-delete-role-test'})).data;
  assert.equal((await request(`/categories/${soft.id}`,'DELETE')).status,204);
  assert.equal((await request(`/categories/${soft.id}`,'GET',undefined,auth)).status,403);
  assert.equal((await request('/categories/lookup','GET',undefined,auth)).data.items.some(r=>r.id===soft.id),false);
  assert.equal((await request(`/categories/${created.data.id}?hard=true`,'DELETE')).status,204);
  assert.equal((await request(`/categories/${soft.id}?hard=true`,'DELETE')).status,204);
});
test('only an administrator may change roles; last administrator is protected',async()=>{
  const manager=(await request('/auth/login','POST',{email:'manager@example.test',password:'Manager123!'},{Authorization:''})).data;
  assert.equal((await request('/auth/users','GET',undefined,{Authorization:`Bearer ${manager.accessToken}`})).status,403);
  const users=(await request('/auth/users')).data.items;
  const admin=users.find(u=>u.role==='administrator');
  assert.equal((await request(`/auth/users/${admin.id}/role`,'PATCH',{role:'customer'})).status,409);
  assert.equal((await request(`/auth/users/${users.find(u=>u.role==='customer').id}/role`,'PATCH',{role:'manager'})).status,200);
});
test('expired access token can be rotated; old access and refresh tokens stop working',async()=>{
  const short=createApi({dataFile:path.join(temp,'ttl-catalog.json'),authFile:path.join(temp,'ttl-auth.json'),ttlSeconds:1,log:()=>{}});
  await new Promise(resolve=>short.listen(0,'127.0.0.1',resolve));
  const url=`http://127.0.0.1:${short.address().port}/api`;
  const call=async(resource,method='GET',body,headers={})=>{
    const response=await fetch(url+resource,{method,headers:{...(body?{'Content-Type':'application/json'}:{}),...headers},body:body?JSON.stringify(body):undefined});
    return {status:response.status,data:response.status===204?null:await response.json()};
  };
  try {
    const login=await call('/auth/login','POST',{email:'client@example.test',password:'Client123!'});assert.equal(login.status,200);
    await new Promise(resolve=>setTimeout(resolve,1050));
    assert.equal((await call('/auth/me','GET',undefined,{Authorization:`Bearer ${login.data.accessToken}`})).status,401);
    const refreshed=await call('/auth/refresh','POST',{refreshToken:login.data.refreshToken});assert.equal(refreshed.status,200);
    assert.equal((await call('/auth/me','GET',undefined,{Authorization:`Bearer ${refreshed.data.accessToken}`})).status,200);
    assert.equal((await call('/auth/refresh','POST',{refreshToken:login.data.refreshToken})).status,401);
  } finally { await new Promise(resolve=>short.close(resolve)); }
});
test('absolute session lifetime rejects refresh even if the access token remains fresh',async()=>{
  const short=createApi({dataFile:path.join(temp,'session-catalog.json'),authFile:path.join(temp,'session-auth.json'),ttlSeconds:60,maxSessionSeconds:1,log:()=>{}});
  await new Promise(resolve=>short.listen(0,'127.0.0.1',resolve));
  const url=`http://127.0.0.1:${short.address().port}/api`;
  try {
    const login=await fetch(url+'/auth/login',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:'client@example.test',password:'Client123!'})});
    const session=await login.json();assert.equal(login.status,200);
    await new Promise(resolve=>setTimeout(resolve,1050));
    const refresh=await fetch(url+'/auth/refresh',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({refreshToken:session.refreshToken})});
    assert.equal(refresh.status,401);
    const stillFresh=await fetch(url+'/auth/me',{headers:{Authorization:`Bearer ${session.accessToken}`}});
    assert.equal(stillFresh.status,401);
  } finally { await new Promise(resolve=>short.close(resolve)); }
});
test('health and CORS preflight are real HTTP responses',async()=>{
  assert.equal((await request('/__health')).data.status,'ok');
  const ok=await request('/cars','OPTIONS',undefined,{Origin:'http://localhost:5555','Access-Control-Request-Method':'POST','Access-Control-Request-Headers':'content-type'});
  assert.equal(ok.status,204); assert.equal(ok.headers.get('access-control-allow-origin'),'http://localhost:5555');
  assert.match(ok.headers.get('access-control-allow-methods'),/DELETE/);
  const denied=await request('/cars','OPTIONS',undefined,{Origin:'http://localhost:5556'});
  assert.equal(denied.status,403); assert.equal(denied.headers.get('access-control-allow-origin'),null);
});
test('server filters, sorts and paginates before returning items',async()=>{
  const first=await request('/cars?size=10&page=1&sort=price,desc');
  const second=await request('/cars?size=10&page=2&sort=price,desc');
  assert.equal(first.data.total,30); assert.equal(first.data.items.length,10); assert.equal(second.data.page,2);
  assert.ok(first.data.items.at(-1).price>=second.data.items[0].price);
  assert.equal(first.data.items.some(a=>second.data.items.some(b=>a.id===b.id)),false);
  const filtered=await request('/cars?manufacturerId=1&search=BMW&sort=year,desc');
  assert.ok(filtered.data.items.length>0); assert.ok(filtered.data.items.every(r=>r.manufacturerId===1));
  assert.equal((await request('/cars?search=NO_MATCH_12897')).data.total,0);
});
test('all five resources support CRUD, soft/hard delete, restore and bulk delete',async()=>{
  const created=[];
  async function create(k,d) { const r=await request(`/${k}`,'POST',d); assert.equal(r.status,201,JSON.stringify(r.data));created.push([k,r.data.id]);return r.data; }
  const category=await create('categories',{name:'API test category'});
  const maker=await create('manufacturers',{name:'API test maker',country:'Россия',foundationYear:2000});
  const model=await create('models',{manufacturerId:maker.id,name:'API model',productionStartYear:2020,categoryIds:[category.id]});
  const source=(await request('/cars/1')).data;
  const car=await create('cars',{...source,id:undefined,manufacturerId:maker.id,modelId:model.id,vin:'TESTCAR0000000001'});
  const customer=await create('customers',{firstName:'Тестовый',lastName:'Клиент',email:'api-test@example.test',phone:'+7 900 100-20-30',birthDate:'1990-01-01',driverLicense:{number:'API-123456',issueDate:'2020-01-01',expiryDate:'2030-01-01',categories:['B']}});
  assert.equal(customer.driverLicense.customerId,customer.id);
  for(const [k,id] of created) {
    const row=(await request(`/${k}/${id}`)).data;
    const changed=await request(`/${k}/${id}`,'PUT',{...row,description:'Обновлено'});
    assert.equal(changed.status,200,JSON.stringify(changed.data));
  }
  assert.equal((await request(`/manufacturers/${maker.id}`,'DELETE')).status,409);
  assert.equal((await request(`/categories/${category.id}`,'DELETE')).status,409);
  // Delete dependents before their references. Verify all operations on each kind.
  for(const [k,id] of [created[3],created[4],created[2],created[0],created[1]]) {
    assert.equal((await request(`/${k}/${id}`,'DELETE')).status,204);
    assert.ok((await request(`/${k}/${id}`)).data.deletedAt);
    assert.equal((await request(`/${k}/${id}/restore`,'POST')).status,204);
    assert.equal((await request(`/${k}/${id}`)).data.deletedAt,null);
    assert.equal((await request(`/${k}/bulk-delete`,'POST',{ids:[id]})).data.deleted,1);
    assert.equal((await request(`/${k}/${id}?hard=true`,'DELETE')).status,204);
    assert.equal((await request(`/${k}/${id}`)).status,404);
  }
});
test('server independently validates duplicate VIN/email/license and model ownership',async()=>{
  const car=(await request('/cars/1')).data;
  const duplicate=await request('/cars','POST',car);
  assert.equal(duplicate.status,422); assert.ok(duplicate.data.errors.vin);
  const foreign=(await request('/models/lookup')).data.items.find(m=>m.manufacturerId!==car.manufacturerId);
  const mismatch=await request('/cars','POST',{...car,vin:'TESTCAR0000000002',modelId:foreign.id});
  assert.equal(mismatch.status,422); assert.ok(mismatch.data.errors.modelId);
  const customer=(await request('/customers/2')).data;
  const email=await request('/customers','POST',{...customer,driverLicense:null});
  assert.equal(email.status,422); assert.ok(email.data.errors.email);
  const license=await request('/customers','POST',{...customer,email:'another-api@example.test'});
  assert.equal(license.status,422); assert.ok(license.data.errors['license.number']);
});
test('bulk conflict is atomic and overview/lookup are separate resources',async()=>{
  const category=(await request('/categories','POST',{name:'Unlinked test category'})).data;
  const blocked=await request('/categories/bulk-delete','POST',{ids:[category.id,1]});
  assert.equal(blocked.status,409); assert.equal((await request(`/categories/${category.id}`)).data.deletedAt,null);
  assert.equal((await request(`/categories/${category.id}?hard=true`,'DELETE')).status,204);
  const overview=(await request('/overview')).data;
  assert.equal(overview.totals.cars,30); assert.equal(overview.cars.length,3);
  assert.equal((await request('/models/lookup')).data.items.length,24);
});
test('diagnostic 500/delay work and writes survive restarting server',async()=>{
  assert.equal((await request('/cars?__fail=500')).status,500);
  const start=Date.now(); assert.equal((await request('/cars?__delay=40')).status,200); assert.ok(Date.now()-start>=35);
  const row=(await request('/categories','POST',{name:'Persisted API category'})).data;
  const reopened=createApi({dataFile,authFile,log:()=>{}});
  await new Promise(resolve=>reopened.listen(0,'127.0.0.1',resolve));
  try { const response=await fetch(`http://127.0.0.1:${reopened.address().port}/api/categories/${row.id}`,{headers:{Authorization:`Bearer ${adminToken}`}});assert.equal((await response.json()).name,'Persisted API category'); }
  finally { await new Promise(resolve=>reopened.close(resolve)); }
  await request(`/categories/${row.id}?hard=true`,'DELETE');
});
test('nested driver license updates and removal are atomic with the customer',async()=>{
  const payload={firstName:'Тестовый',lastName:'Удостоверение',email:'license-atomic@example.test',phone:'+7 900 500-20-30',birthDate:'1990-01-01',driverLicense:{number:'ATOMIC-123456',issueDate:'2020-01-01',expiryDate:'2030-01-01',categories:['B']}};
  const created=await request('/customers','POST',payload);assert.equal(created.status,201);
  const original=created.data, id=original.id;
  const changed=await request(`/customers/${id}`,'PUT',{...original,driverLicense:{...original.driverLicense,number:'ATOMIC-654321'}});
  assert.equal(changed.status,200);assert.equal(changed.data.driverLicense.id,original.driverLicense.id);assert.equal(changed.data.driverLicense.customerId,id);
  const invalid=await request(`/customers/${id}`,'PUT',{...changed.data,firstName:'Другой',driverLicense:{...changed.data.driverLicense,expiryDate:'2010-01-01'}});
  assert.equal(invalid.status,422);assert.equal((await request(`/customers/${id}`)).data.firstName,'Тестовый');
  const removed=await request(`/customers/${id}`,'PUT',{...changed.data,driverLicense:null});assert.equal(removed.status,200);assert.equal(removed.data.driverLicense,null);
  const restored=await request(`/customers/${id}`,'PUT',{...removed.data,driverLicense:payload.driverLicense});assert.equal(restored.status,200);assert.equal(restored.data.driverLicense.customerId,id);
  assert.equal((await request(`/customers/${id}?hard=true`,'DELETE')).status,204);
});
