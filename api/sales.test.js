'use strict';
const {test,before,after}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');const os=require('node:os');const path=require('node:path');
const {createApi}=require('../mock-server');
let server,base,temp,files,token={},customer,car;
async function request(resource,method='GET',data,as='manager'){
 const r=await fetch(base+resource,{method,headers:{Authorization:`Bearer ${token[as]||''}`,...(data?{'Content-Type':'application/json'}:{})},body:data?JSON.stringify(data):undefined});
 const t=await r.text();return {status:r.status,data:t?JSON.parse(t):null};
}
before(async()=>{
 temp=fs.mkdtempSync(path.join(os.tmpdir(),'autocatalog-sales-'));
 files={dataFile:path.join(temp,'catalog.json'),authFile:path.join(temp,'auth.json'),log:()=>{}};
 server=createApi(files);await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));base=`http://127.0.0.1:${server.address().port}/api`;
 for(const [role,email,password] of [['manager','manager@example.test','Manager123!'],['administrator','admin@example.test','Admin123!'],['customer','client@example.test','Client123!']]){
  token[role]=(await request('/auth/login','POST',{email,password},'none')).data.accessToken;
 }
 const c=await request('/customers','POST',{firstName:'Клиент',lastName:'Проверочный',email:'client@example.test',phone:'+7 900 111-22-33',birthDate:'1990-01-01'});
 assert.equal(c.status,201);customer=c.data;
 car=(await request('/cars')).data.items[0];
});
after(async()=>{
 await new Promise(resolve=>server.close(resolve));
 assert.ok(path.resolve(temp).startsWith(path.resolve(os.tmpdir())+path.sep));
 assert.ok(path.basename(temp).startsWith('autocatalog-sales-'));fs.rmSync(temp,{recursive:true,force:true});
});
let sequence=0;
const payload=()=>({number:`CHECK-${++sequence}`,customer:String(customer.id),manager:'2',date:new Date().toISOString().slice(0,10),comment:'Учебный заказ',items:[{car:String(car.id),priceMinor:1000000,discountBasisPoints:1000}]});
async function create(){const r=await request('/sales/orders','POST',payload());assert.equal(r.status,201,JSON.stringify(r.data));return r.data;}
test('sales options contain real customers, managers and car VINs',async()=>{
 const r=await request('/sales/options');assert.equal(r.status,200);assert.ok(r.data.customers.some(c=>c.id===String(customer.id)));assert.equal(r.data.managers[0].id,'2');assert.ok(r.data.cars[0].detail.includes('VIN:'));assert.equal((await request('/sales/options','GET',undefined,'customer')).status,403);
});
test('order and initial items are stored atomically and survive reopen',async()=>{
 const order=await create(),r=await request(`/sales/orders/${order.id}`);assert.equal(r.status,200);assert.equal(r.data.items.length,1);assert.equal(r.data.items[0].priceMinor,1000000);assert.ok(r.data.items[0].vin);
 const second=createApi(files);await new Promise(resolve=>second.listen(0,'127.0.0.1',resolve));
 try{const response=await fetch(`http://127.0.0.1:${second.address().port}/api/sales/orders/${order.id}`,{headers:{Authorization:`Bearer ${token.manager}`}});assert.equal(response.status,200);assert.equal((await response.json()).items.length,1);}finally{await new Promise(resolve=>second.close(resolve));}
});
test('invalid initial item rolls back the whole order',async()=>{
 const data=payload();data.items.push({...data.items[0],car:'999999'});
 const before=(await request('/sales/orders')).data.total;
 const r=await request('/sales/orders','POST',data);assert.equal(r.status,422);assert.ok(r.data.errors.car);assert.equal((await request('/sales/orders')).data.total,before);
});
test('duplicate car and invalid discount return field validation errors',async()=>{
 const data=payload();data.items.push({...data.items[0]});assert.equal((await request('/sales/orders','POST',data)).status,422);
 const d=payload();d.items[0].discountBasisPoints=1001;const r=await request('/sales/orders','POST',d);assert.equal(r.status,422);assert.ok(r.data.errors.discount);
});
test('order creation is manager-only and customer sees only own orders',async()=>{
 assert.equal((await request('/sales/orders','POST',payload(),'customer')).status,403);
 assert.equal((await request('/sales/orders','POST',payload(),'administrator')).status,403);
 const order=await create();assert.equal((await request(`/sales/orders/${order.id}`,'GET',undefined,'customer')).status,200);
 const other=payload();other.customer='1';const created=await request('/sales/orders','POST',other);assert.equal(created.status,201);
 assert.equal((await request(`/sales/orders/${created.data.id}`,'GET',undefined,'customer')).status,404);
 assert.equal((await request('/sales/orders?includeDeleted=true','GET',undefined,'customer')).status,403);
});
test('server filters, sorts and paginates orders',async()=>{
 for(let i=0;i<11;i++)await create();
 const r=await request(`/sales/orders?search=CHECK-&customer=${customer.id}&manager=2&status=draft&pageSize=10&page=2&sort=number`);
 assert.equal(r.status,200);assert.equal(r.data.page,2);assert.ok(r.data.total>10);assert.ok(r.data.items.length<=10);assert.ok(r.data.items.every(o=>o.customer===String(customer.id)&&o.manager==='2'&&o.status==='draft'));
 assert.equal((await request('/sales/orders?search=does-not-exist')).data.total,0);
});
test('duplicate order number and invalid relations are rejected',async()=>{
 const data=payload();assert.equal((await request('/sales/orders','POST',data)).status,201);assert.equal((await request('/sales/orders','POST',data)).status,409);
 const bad=payload();bad.manager='1';bad.customer='99999';bad.date='2026-02-30';const r=await request('/sales/orders','POST',bad);assert.equal(r.status,422);assert.ok(r.data.errors.manager&&r.data.errors.customer&&r.data.errors.date);
});
test('reservation conflict, full payment and final status are enforced on server',async()=>{
 const order=await create();assert.equal((await request(`/sales/orders/${order.id}/status`,'POST',{status:'agreed'})).status,204);
 const second=await create();assert.equal((await request(`/sales/orders/${second.id}/status`,'POST',{status:'agreed'})).status,409);
 assert.equal((await request(`/sales/orders/${order.id}/status`,'POST',{status:'completed'})).status,409);
 const pay={order:order.id,date:payload().date,method:'bankTransfer',status:'confirmed',amountMinor:900001};
 const over=await request('/sales/payments','POST',pay);assert.equal(over.status,422);assert.ok(over.data.errors.amount);
 pay.amountMinor=900000;assert.equal((await request('/sales/payments','POST',pay)).status,201);
 assert.equal((await request(`/sales/orders/${order.id}/status`,'POST',{status:'completed'})).status,204);
 assert.equal((await request('/sales/items','POST',{order:order.id,car:'2',priceMinor:100,discountBasisPoints:0})).status,409);
 assert.equal((await request(`/sales/orders/${order.id}`,'DELETE')).status,409);
});
test('logical delete, restore, bulk partial failures and physical delete respect roles',async()=>{
 const order=await create();assert.equal((await request(`/sales/orders/${order.id}`,'DELETE')).status,204);
 assert.ok((await request(`/sales/orders/${order.id}`)).data.order.deletedAt);
 assert.equal((await request(`/sales/orders/${order.id}`,'GET',undefined,'customer')).status,404);
 assert.equal((await request(`/sales/orders/${order.id}/restore`,'POST',{},'manager')).status,403);
 assert.equal((await request(`/sales/orders/${order.id}/restore`,'POST',{},'administrator')).status,204);
 const bulk=await request('/sales/orders/bulk-delete','POST',{ids:[order.id,'missing']});assert.deepEqual(bulk.data.processed,[order.id]);assert.ok(bulk.data.rejected.missing);
 const item=(await request(`/sales/orders/${order.id}`)).data.items[0];
 assert.equal((await request(`/sales/orders/${order.id}?hard=true`,'DELETE',undefined,'administrator')).status,409);
 assert.equal((await request(`/sales/items/${item.id}`,'DELETE')).status,409); // Parent is deleted.
 assert.equal((await request(`/sales/orders/${order.id}/restore`,'POST',{},'administrator')).status,204);
 assert.equal((await request(`/sales/items/${item.id}`,'DELETE')).status,204);
 assert.equal((await request(`/sales/items/${item.id}?hard=true`,'DELETE',undefined,'administrator')).status,204);
 assert.equal((await request(`/sales/orders/${order.id}`,'DELETE')).status,204);
 assert.equal((await request(`/sales/orders/${order.id}?hard=true`,'DELETE',undefined,'administrator')).status,204);
 assert.equal((await request(`/sales/orders/${order.id}`)).status,404);
});
test('orders prevent deleting referenced catalog entities',async()=>{
 await create();assert.equal((await request(`/customers/${customer.id}?hard=true`,'DELETE',undefined,'administrator')).status,409);assert.equal((await request(`/cars/${car.id}`,'DELETE')).status,409);
});
