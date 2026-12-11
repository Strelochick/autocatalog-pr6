'use strict';
const {randomUUID}=require('node:crypto');

// Extension of the existing REST API. Orders, items and payments are committed
// together into its existing atomically replaced JSON file.
function createSalesApi({getDb,getUsers,persist,body,send,HttpError}) {
  const fail=(status,message,errors)=>{throw new HttpError(status,message,errors);};
  const role=(p,...allowed)=>{if(!allowed.includes(p.user.role))fail(403,'Недостаточно прав для этой операции');};
  const source=()=>getDb().sales;
  const entity=(kind,id)=>getDb().entities[kind].find(r=>String(r.id)===String(id));
  const owner=(order,user)=>{
    const customer=entity('customers',order.customer);
    return customer && (customer.userId!=null ? customer.userId===user.id : customer.email.toLowerCase()===user.email.toLowerCase());
  };
  const visible=(order,p)=>order && (p.user.role!=='customer'||!order.deletedAt&&owner(order,p.user));
  const name=c=>c?`${c.lastName} ${c.firstName} ${c.patronymic||''}`.trim():'';
  const present=o=>({...o,customerName:name(entity('customers',o.customer)),managerName:getUsers().find(u=>String(u.id)===o.manager)?.name||''});
  const carName=c=>{if(!c)return '';const brand=entity('manufacturers',c.manufacturerId)?.name||c.brand||'';const model=entity('models',c.modelId)?.name||c.model||'';return `${brand} ${model}`.trim();};
  const today=()=>new Date().toISOString().slice(0,10);
  function date(value,key,errors){
    const t=typeof value==='string'?value.slice(0,10):'';
    if(!/^\d{4}-\d{2}-\d{2}$/.test(t)||Number.isNaN(Date.parse(t))||new Date(t).toISOString().slice(0,10)!==t||t>today()||t<'1900-01-01')errors[key]='Укажите существующую дату не позднее сегодняшней';
    return t;
  }
  const text=(v,max)=>typeof v==='string'&&v.trim().length<=max?v.trim():null;
  function orderData(d,id){
    const errors={},number=text(d.number,40),comment=text(d.comment??'',1000);
    if(!number||!/^[А-Яа-яA-Za-z0-9][А-Яа-яA-Za-z0-9 /-]{1,39}$/.test(number))errors.number='От 2 до 40 букв, цифр, пробелов, / или -';
    if(comment==null)errors.comment='Комментарий — не более 1000 символов';
    const customer=entity('customers',d.customer),manager=getUsers().find(u=>String(u.id)===String(d.manager));
    if(!customer||customer.deletedAt)errors.customer='Выберите действующего клиента';
    if(!manager||manager.role!=='manager'||manager.active===false||manager.deletedAt)errors.manager='Выберите действующего менеджера';
    const day=date(d.date,'date',errors);
    if(Object.keys(errors).length)fail(422,'Проверьте поля заказа',errors);
    if(source().orders.some(o=>o.id!==id&&o.number.toLowerCase()===number.toLowerCase()))fail(409,'Заказ с таким номером уже существует. Измените номер.');
    return {number,customer:String(customer.id),manager:String(manager.id),date:day,comment};
  }
  const lineTotal=i=>Number(BigInt(i.priceMinor)-(BigInt(i.priceMinor)*BigInt(i.discountBasisPoints)+5000n)/10000n);
  const totals=(db,id,excludedPayment)=>{
    const total=db.sales.items.filter(i=>i.order===id&&!i.deletedAt).reduce((s,i)=>s+lineTotal(i),0);
    const paid=db.sales.payments.filter(p=>p.order===id&&p.id!==excludedPayment&&!p.deletedAt&&p.status==='confirmed').reduce((s,p)=>s+p.amountMinor,0);
    return {total,paid,balance:Math.max(0,total-paid)};
  };
  function itemData(d,orderId,id,db=getDb()){
    const errors={},car=entity('cars',d.car);
    if(!car||car.deletedAt)errors.car='Выберите действующий автомобиль';
    if(!Number.isSafeInteger(d.priceMinor)||d.priceMinor<1||d.priceMinor>999999999999)errors.price='Положительная цена с точностью до копейки';
    if(!Number.isInteger(d.discountBasisPoints)||d.discountBasisPoints<0||d.discountBasisPoints>1000)errors.discount='Скидка от 0 до 10%';
    if(db.sales.items.some(i=>i.order===orderId&&i.id!==id&&!i.deletedAt&&i.car===String(d.car)))errors.car='Автомобиль уже есть в заказе';
    if(Object.keys(errors).length)fail(422,'Проверьте автомобиль и цену',errors);
    if(db.sales.items.filter(i=>i.order===orderId&&!i.deletedAt&&i.id!==id).length>=100)fail(409,'В заказе допускается не более 100 автомобилей');
    return {order:orderId,car:String(car.id),priceMinor:d.priceMinor,discountBasisPoints:d.discountBasisPoints};
  }
  function getOrder(id,p){const order=source().orders.find(o=>o.id===id);if(!visible(order,p))fail(404,'Заказ не найден');return order;}
  function requireDraft(order){if(order.deletedAt||order.status!=='draft')fail(409,'Изменять состав можно только у действующего черновика');}
  function checkReservation(order,db){
    const carIds=db.sales.items.filter(i=>i.order===order.id&&!i.deletedAt).map(i=>i.car);
    if(!carIds.length)fail(409,'Сначала добавьте автомобиль в заказ');
    if(carIds.some(id=>!entity('cars',id)||entity('cars',id).deletedAt))fail(409,'В заказе есть удалённый автомобиль');
    const occupied=db.sales.items.find(i=>!i.deletedAt&&carIds.includes(i.car)&&i.order!==order.id&&db.sales.orders.some(o=>o.id===i.order&&!o.deletedAt&&['agreed','completed'].includes(o.status)));
    if(occupied)fail(409,'Автомобиль уже зарезервирован или продан в другом заказе');
  }
  function remove(db,kind,id,p,hard=false){
    const collection=db.sales[kind],record=collection.find(r=>r.id===id);if(!record)fail(404,'Запись не найдена');
    if(hard){
      role(p,'administrator');if(!record.deletedAt)fail(409,'Сначала переместите запись в удалённые');
      if(kind==='orders'&&(db.sales.items.some(i=>i.order===id)||db.sales.payments.some(i=>i.order===id)))fail(409,'Сначала удалите связанные позиции и оплаты');
      db.sales[kind]=collection.filter(r=>r.id!==id);return;
    }
    role(p,'manager','administrator');
    if(kind==='items')requireDraft(db.sales.orders.find(o=>o.id===record.order));
    if(kind==='payments'&&db.sales.orders.find(o=>o.id===record.order)?.status!=='agreed')fail(409,'Изменять оплаты можно у согласованного заказа');
    if(kind==='orders'&&(record.status==='completed'||totals(db,id).paid>0))fail(409,'Нельзя удалить завершённый или оплаченный заказ');
    record.deletedAt=new Date().toISOString();
  }
  return async function handle(req,res,url,p){
    if(!url.pathname.startsWith('/api/sales/'))return false;
    const [, , ,kind,id,action,...rest]=url.pathname.split('/');
    if(rest.length)fail(404,'Ресурс не найден');
    if(kind==='options'&&req.method==='GET'&&!id){
      role(p,'manager','administrator');
      send(res,200,{
        customers:getDb().entities.customers.filter(c=>!c.deletedAt).map(c=>({id:String(c.id),label:name(c),detail:`${c.email} · ${c.phone}`})),
        managers:getUsers().filter(u=>u.role==='manager'&&u.active!==false&&!u.deletedAt).map(u=>({id:String(u.id),label:u.name,detail:u.email})),
        cars:getDb().entities.cars.filter(c=>!c.deletedAt).map(c=>({id:String(c.id),label:carName(c),detail:`VIN: ${c.vin}`,priceMinor:Math.round(c.price*100)})),
      });return true;
    }
    if(!['orders','items','payments'].includes(kind))fail(404,'Ресурс заказов не найден');
    if(kind==='orders'&&req.method==='GET'&&!id){
      const q=url.searchParams;
      if(q.get('includeDeleted')==='true')role(p,'administrator');
      let rows=source().orders.filter(o=>visible(o,p)&&(q.get('includeDeleted')==='true'||!o.deletedAt));
      const s=(q.get('search')||'').trim().toLowerCase();if(s)rows=rows.filter(o=>o.number.toLowerCase().includes(s));
      for(const key of ['customer','manager','status'])if(q.get(key))rows=rows.filter(o=>o[key]===q.get(key));
      if(q.get('dateFrom'))rows=rows.filter(o=>o.date.slice(0,10)>=q.get('dateFrom'));
      if(q.get('dateTo'))rows=rows.filter(o=>o.date.slice(0,10)<=q.get('dateTo'));
      const sort=['date','-date','number','-number'].includes(q.get('sort'))?q.get('sort'):'-date',field=sort.replace('-',''),direction=sort.startsWith('-')?-1:1;
      rows.sort((a,b)=>direction*a[field].localeCompare(b[field],'ru')||a.id.localeCompare(b.id));
      const size=[10,25,50].includes(Number(q.get('pageSize')))?Number(q.get('pageSize')):10;
      const page=Math.min(Math.max(1,Math.floor(Number(q.get('page')))||1),Math.max(1,Math.ceil(rows.length/size)));
      send(res,200,{items:rows.slice((page-1)*size,page*size).map(present),page,size,total:rows.length});return true;
    }
    if(kind==='orders'&&id&&req.method==='GET'&&!action){
      const order=getOrder(id,p),childVisible=r=>r.order===id&&(p.user.role!=='customer'||!r.deletedAt);
      send(res,200,{order:present(order),items:source().items.filter(childVisible).map(i=>({...i,carLabel:carName(entity('cars',i.car)),vin:entity('cars',i.car)?.vin||''})),payments:source().payments.filter(childVisible)});return true;
    }
    if(kind==='orders'&&!id&&req.method==='POST'){
      role(p,'manager');const data=await body(req),valid=orderData(data),next=cloneDb();
      const order={...valid,id:randomUUID(),status:'draft',deletedAt:null};next.sales.orders.push(order);
      if(data.items!==undefined){
        if(!Array.isArray(data.items)||!data.items.length||data.items.length>100)fail(422,'Проверьте состав заказа',{items:'Добавьте от 1 до 100 автомобилей'});
        for(const item of data.items)next.sales.items.push({...itemData(item,order.id,null,next),id:randomUUID(),deletedAt:null});
      }
      // Bind a verified existing account by its unique login email; never by a client-supplied user ID.
      const customer=next.entities.customers.find(c=>String(c.id)===order.customer);
      const account=getUsers().find(u=>u.role==='customer'&&u.email.toLowerCase()===customer.email.toLowerCase());
      if(account&&customer.userId==null)customer.userId=account.id;
      persist(next);send(res,201,present(order));return true;
    }
    if(kind==='orders'&&id==='bulk-delete'&&req.method==='POST'){
      role(p,'manager','administrator');const d=await body(req);if(!Array.isArray(d.ids)||!d.ids.length||d.ids.length>100)fail(422,'Выберите от 1 до 100 заказов');
      const next=cloneDb(),processed=[],rejected={};for(const key of [...new Set(d.ids)]){try{remove(next,'orders',key,p);processed.push(key);}catch(e){rejected[key]=e.message;}}
      persist(next);send(res,200,{processed,rejected});return true;
    }
    if(kind==='orders'&&id&&req.method==='PUT'&&!action){
      role(p,'manager');const order=getOrder(id,p);requireDraft(order);const data=await body(req),valid=orderData(data,id),next=cloneDb();
      Object.assign(next.sales.orders.find(o=>o.id===id),valid);persist(next);send(res,200,present(next.sales.orders.find(o=>o.id===id)));return true;
    }
    if(kind==='orders'&&id&&action==='status'&&req.method==='POST'){
      role(p,'manager');const order=getOrder(id,p),d=await body(req),next=cloneDb();
      if(order.deletedAt||!({draft:['agreed','cancelled'],agreed:['completed','cancelled']}[order.status]||[]).includes(d.status))fail(409,'Этот переход статуса недоступен');
      if(d.status==='agreed')checkReservation(order,next);
      if(d.status==='completed'&&totals(next,id).balance>0)fail(409,'Для завершения требуется полная оплата');
      if(d.status==='cancelled'&&totals(next,id).paid>0)fail(409,'Сначала отмените подтверждённые оплаты');
      next.sales.orders.find(o=>o.id===id).status=d.status;persist(next);send(res,204);return true;
    }
    if(['items','payments'].includes(kind)&&!action&&['POST','PUT'].includes(req.method)){
      role(p,'manager');const d=await body(req),existing=id?source()[kind].find(r=>r.id===id):null;
      if(id&&!existing)fail(404,'Запись не найдена');
      const order=getOrder(existing?.order||d.order,p);if(order.deletedAt||existing?.deletedAt)fail(409,'Сначала восстановите запись');
      if(existing&&d.order!==existing.order)fail(409,'Нельзя переносить запись в другой заказ');
      let valid;
      if(kind==='items'){requireDraft(order);valid=itemData(d,order.id,id);}
      else {
        if(order.status!=='agreed')fail(409,'Оплаты доступны у согласованного заказа');
        const errors={},day=date(d.date,'date',errors),comment=text(d.comment??'',1000);
        if(!Number.isSafeInteger(d.amountMinor)||d.amountMinor<1||d.amountMinor>999999999999)errors.amount='Положительная сумма с точностью до копейки';
        if(!['bankTransfer','card','cash'].includes(d.method))errors.method='Выберите способ оплаты';
        if(!['pending','confirmed','cancelled'].includes(d.status))errors.status='Выберите статус';
        if(comment==null)errors.comment='Не более 1000 символов';
        if(Object.keys(errors).length)fail(422,'Проверьте поля оплаты',errors);
        if(d.status==='confirmed'&&d.amountMinor>totals(getDb(),order.id,id).balance)fail(422,'Сумма превышает остаток',{amount:'Сумма превышает остаток к оплате'});
        valid={order:order.id,amountMinor:d.amountMinor,date:day,method:d.method,status:d.status,comment};
      }
      const record={...valid,id:id||randomUUID(),deletedAt:null},next=cloneDb();
      if(id)next.sales[kind]=next.sales[kind].map(r=>r.id===id?record:r);else next.sales[kind].push(record);
      persist(next);send(res,id?200:201,record);return true;
    }
    if(id&&req.method==='DELETE'&&!action){const next=cloneDb();remove(next,kind,id,p,url.searchParams.get('hard')==='true');persist(next);send(res,204);return true;}
    if(id&&action==='restore'&&req.method==='POST'){
      role(p,'administrator');const next=cloneDb(),record=next.sales[kind].find(r=>r.id===id);if(!record)fail(404,'Запись не найдена');
      if(kind!=='orders'){
        const order=next.sales.orders.find(o=>o.id===record.order);if(!order||order.deletedAt)fail(409,'Сначала восстановите заказ');
        if(kind==='items'){requireDraft(order);itemData(record,record.order,id,next);}
        if(kind==='payments'&&record.status==='confirmed'&&record.amountMinor>totals(next,record.order,id).balance)fail(409,'Восстановление вызовет переплату');
      }else if(['agreed','completed'].includes(record.status))checkReservation(record,next);
      record.deletedAt=null;persist(next);send(res,204);return true;
    }
    fail(404,'Ресурс заказов не найден');
  };
  function cloneDb(){return structuredClone(getDb());}
}
module.exports={createSalesApi};
