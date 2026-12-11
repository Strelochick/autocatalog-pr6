import fs from 'node:fs';
const base=process.argv[2]||'https://autocatalog-pr6-api.onrender.com/api';
const output=process.argv[3]||'.report-work/legacy-public-backup-20261211.json';
let session;
async function call(path,method='GET',body){
 const r=await fetch(base+path,{method,headers:{'Content-Type':'application/json',...(session?{Authorization:`Bearer ${session.accessToken}`}:{})},body:body?JSON.stringify(body):undefined});
 const data=r.status===204?null:await r.json();if(!r.ok)throw Error(`${method} ${path}: ${r.status}`);return data;
}
async function all(path){const out=[];for(let page=1;;page++){const r=await call(`${path}${path.includes('?')?'&':'?'}page=${page}&size=50&pageSize=50`);out.push(...r.items);if(page*r.size>=r.total||!r.items.length)break;}return out;}
try{
 session=await call('/auth/login','POST',{email:'admin@example.test',password:'Admin123!'});
 const entities={};for(const kind of ['manufacturers','categories','models','cars','customers'])entities[kind]=await all(`/${kind}?includeDeleted=true`);
 const orders=await all('/sales/orders?includeDeleted=true'),sales={orders:[],items:[],payments:[]};
 for(const order of orders){const bundle=await call(`/sales/orders/${order.id}`);sales.orders.push(bundle.order);sales.items.push(...bundle.items);sales.payments.push(...bundle.payments);}
 fs.writeFileSync(output,JSON.stringify({exportedAt:new Date().toISOString(),entities,sales},null,2));
 console.log('Private export saved:',output,'counts:',Object.fromEntries(Object.entries(entities).map(([k,v])=>[k,v.length])),'orders:',sales.orders.length);
}finally{if(session)await call('/auth/logout','POST',{refreshToken:session.refreshToken});}
