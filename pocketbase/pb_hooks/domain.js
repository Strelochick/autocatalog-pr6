// Domain constraints executed inside PocketBase's SQLite transactions.
function fail(code,message,fields){const data={};for(const key in fields||{})data[key]=new ValidationError('invalid',fields[key]);throw new ApiError(code,message,data);}
function rows(app,kind,filter,params){return app.findRecordsByFilter(kind,filter,'',0,0,params||{});}
function exists(app,kind,filter,params){return app.findRecordsByFilter(kind,filter,'',1,0,params||{}).length>0;}
function active(app,kind,id){try{const r=app.findRecordById(kind,id);return !r.getString('deletedAt')?r:null;}catch(_){return null;}}
function account(r){return {id:r.getInt('legacyId'),recordId:r.id,name:r.getString('name'),email:r.email(),role:r.getString('role')};}
function nextId(app,kind){const r=app.findRecordsByFilter(kind,'','-legacyId',1,0);return r.length?r[0].getInt('legacyId')+1:1;}
function today(){return new Date().toISOString().slice(0,10);}
function validDate(r,key,errors,required){const t=r.getString(key).slice(0,10);if(!t){if(required)errors[key]='Укажите дату';return;}const n=new Date(t);if(!/^\d{4}-\d{2}-\d{2}$/.test(t)||isNaN(+n)||n.toISOString().slice(0,10)!==t)errors[key]='Укажите существующую дату';}
function total(app,order,except){let sum=0,paid=0;for(const r of rows(app,'order_items','order={:id} && deletedAt=""',{id:order}))sum+=Number((BigInt(r.getInt('priceMinor'))*BigInt(10000-r.getInt('discountBasisPoints'))+5000n)/10000n);for(const p of rows(app,'payments','order={:id} && deletedAt="" && status="confirmed"',{id:order}))if(p.id!==except)paid+=p.getInt('amountMinor');return {sum,paid};}
function dependent(app,kind,id,hard){
 const refs={manufacturers:[['models','manufacturer'],['cars','manufacturer']],categories:[['models','categories']],models:[['cars','carModel']],cars:[['order_items','car']],customers:[['orders','customer']],orders:[['order_items','order'],['payments','order']],users:[['orders','manager'],['customers','user']]};
 if(kind==='orders'&&!hard)return false;
 for(const [child,field] of refs[kind]||[])if(exists(app,child,`${field} ${field==='categories'?'?=':'='} {:id}`,{id}))return true;
 if(kind==='customers'&&hard&&exists(app,'driver_licenses','customer={:id}',{id}))return true;
 return false;
}
function validate(e,creating){
 const app=e.app,r=e.record,k=r.collection().name,old=r.original(),errors={};
 for(const field of r.collection().fields){const value=r.get(field.name);
  if(typeof value==='string'&&typeof field.max==='number'&&field.max>0&&value.length>field.max)errors[field.name]=`Не более ${field.max} символов`;
  if(typeof value==='number'){
   if(typeof field.min==='number'&&value<field.min)errors[field.name]=`Значение не меньше ${field.min}`;
   if(typeof field.max==='number'&&field.max>0&&value>field.max)errors[field.name]=`Значение не больше ${field.max}`;
   if(field.onlyInt&& !Number.isInteger(value))errors[field.name]='Укажите целое число';
  }
 }
 if(!r.getInt('legacyId'))r.set('legacyId',nextId(app,k));
 if(!creating&&r.getInt('legacyId')!==old.getInt('legacyId'))fail(422,'Номер записи изменять нельзя',{legacyId:'Служебное поле'});
 const user=e.auth,role=user?.getString('role'),superuser=e.hasSuperuserAuth();
 const removed=!old.getString('deletedAt')&&r.getString('deletedAt');
 const restored=old.getString('deletedAt')&&!r.getString('deletedAt');
 if(!superuser&&restored&&role!=='administrator')fail(403,'Восстановление доступно администратору');
 if(!superuser&&!creating&&old.getString('deletedAt')&&!restored)fail(409,'Сначала восстановите запись');
 if(removed&&dependent(app,k,r.id,false))fail(409,'Запись используется в связанных данных');
 if(k==='users'){
  const password=e.requestInfo().body.password;
  if(password!==undefined&&!/^(?=.{8,128}$)(?=.*\d)(?=.*[^A-Za-z0-9]).+$/.test(String(password)))errors.password='От 8 до 128 символов, цифра и специальный символ';
  if(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(r.email()))errors.email='Укажите корректную электронную почту';
  if(creating&&!superuser&&role!=='administrator'){r.set('role','customer');r.set('active',true);r.set('deletedAt','');r.set('legacyId',nextId(app,k));}
  if(!creating&&user?.id===r.id&&(!r.getBool('active')||r.getString('deletedAt')||r.getString('role')!=='administrator')&&role==='administrator')fail(409,'Нельзя отключить, удалить или понизить собственную учётную запись');
  if(!creating&&old.getString('role')==='administrator'&&old.getBool('active')&&!old.getString('deletedAt')&&(!r.getBool('active')||r.getString('deletedAt')||r.getString('role')!=='administrator')&&!exists(app,'users','id!={:id} && role="administrator" && active=true && deletedAt=""',{id:r.id}))fail(409,'Должен остаться действующий администратор');
  if(r.getString('name').trim().length<2)errors.name='Имя от 2 до 80 символов';
  if(removed)r.set('active',false);
  if(!creating&&(r.getString('role')!==old.getString('role')||r.getBool('active')!==old.getBool('active')||removed))r.refreshTokenKey();
 }
 if(k==='manufacturers'){
  if(r.getString('name').trim().length<2)errors.name='Название от 2 до 100 символов';
  if(r.getString('country').trim().length<2)errors.country='Укажите страну';
  if(r.getInt('foundationYear')>new Date().getFullYear())errors.foundationYear='Год не позднее текущего';
 }
 if(k==='categories'&&r.getString('name').trim().length<2)errors.name='Название от 2 до 100 символов';
 if(k==='models'){
  if(!active(app,'manufacturers',r.getString('manufacturer')))errors.manufacturerId='Выберите действующего производителя';
  for(const id of r.getStringSlice('categories'))if(!active(app,'categories',id))errors.categoryIds='Выберите действующие категории';
  if(r.getInt('productionEndYear')&&r.getInt('productionEndYear')<r.getInt('productionStartYear'))errors.productionEndYear='Окончание не раньше начала выпуска';
 }
 if(k==='cars'){
  const model=active(app,'models',r.getString('carModel')),maker=active(app,'manufacturers',r.getString('manufacturer'));
  if(!model)errors.modelId='Выберите действующую модель';if(!maker)errors.manufacturerId='Выберите производителя';
  if(model&&model.getString('manufacturer')!==r.getString('manufacturer'))errors.modelId='Модель не относится к производителю';
  if(maker)r.set('brand',maker.getString('name'));if(model)r.set('model',model.getString('name'));
  r.set('vin',r.getString('vin').trim().toUpperCase());if(!/^[A-HJ-NPR-Z0-9]{17}$/.test(r.getString('vin')))errors.vin='VIN содержит 17 допустимых символов';
  if(r.getInt('year')>new Date().getFullYear()+1)errors.year='Недопустимый год';
  if(model&&(r.getInt('year')<model.getInt('productionStartYear')||model.getInt('productionEndYear')&&r.getInt('year')>model.getInt('productionEndYear')))errors.year='Год вне периода выпуска модели';
 }
 if(k==='customers'){
  for(const key of ['firstName','lastName'])if(r.getString(key).trim().length<2)errors[key]='От 2 до 100 символов';
  if(!/^\+?[0-9 ()-]{10,30}$/.test(r.getString('phone')))errors.phone='Укажите телефон в допустимом формате';
  if(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(r.getString('email')))errors.email='Укажите корректную электронную почту';
  validDate(r,'birthDate',errors,role!=='customer'&&!removed&&!restored);
  if(r.getString('birthDate')&&r.getString('birthDate').slice(0,10)>today())errors.birthDate='Дата рождения не может быть в будущем';
  if(role==='customer'&&!superuser){const allowed=['firstName','lastName','patronymic','email','phone','address'];for(const f of r.collection().fields){if(!creating&&!allowed.includes(f.name)&&JSON.stringify(r.get(f.name))!==JSON.stringify(old.get(f.name)))fail(403,'Изменение служебных полей запрещено');}}
 }
 if(k==='driver_licenses'){
  if(!active(app,'customers',r.getString('customer')))errors.customer='Клиент недоступен';
  r.set('number',r.getString('number').trim().toUpperCase());
  if(!/^[A-ZА-Я0-9 -]{6,30}$/.test(r.getString('number')))errors['license.number']='Номер: 6–30 букв, цифр, пробелов или дефисов';
  validDate(r,'issueDate',errors,true);validDate(r,'expiryDate',errors,true);
  if(r.getString('expiryDate')<=r.getString('issueDate'))errors['license.expiryDate']='Окончание позже даты выдачи';
 }
 if(k==='orders'){
  const client=active(app,'customers',r.getString('customer')),manager=active(app,'users',r.getString('manager'));
  if(!client)errors.customer='Выберите клиента';if(!manager||manager.getString('role')!=='manager'||!manager.getBool('active'))errors.manager='Выберите действующего менеджера';
  validDate(r,'date',errors,true);if(r.getString('date').slice(0,10)>today())errors.date='Дата не позднее сегодняшней';
  if(creating&&r.getString('status')!=='draft')errors.status='Новый заказ создаётся черновиком';
  if(!creating){
   const was=old.getString('status'),now=r.getString('status');
   if(!superuser&&role!=='manager'&&!removed&&!restored)fail(403,'Изменение заказа доступно менеджеру');
   if(was!==now){
    if(!({draft:['agreed','cancelled'],agreed:['completed','cancelled']}[was]||[]).includes(now))fail(409,'Этот переход статуса недоступен');
    if(now==='agreed'){
     const items=rows(app,'order_items','order={:id} && deletedAt=""',{id:r.id});if(!items.length)fail(409,'Добавьте автомобиль');
     for(const item of items){if(!active(app,'cars',item.getString('car')))fail(409,'В заказе удалённый автомобиль');if(exists(app,'order_items','car={:car} && order!={:id} && deletedAt="" && order.deletedAt="" && (order.status="agreed" || order.status="completed")',{car:item.getString('car'),id:r.id}))fail(409,'Автомобиль уже зарезервирован или продан');}
    }
    const amounts=total(app,r.id);if(now==='completed'&&(amounts.sum<=0||amounts.paid!==amounts.sum))fail(409,'Для завершения нужна полная подтверждённая оплата');
   }
   if(was!=='draft'&&['number','customer','manager','date','comment'].some(f=>r.getString(f)!==old.getString(f)))fail(409,'Данные изменяются только в черновике');
   if(removed&&(was==='completed'||total(app,r.id).paid>0))fail(409,'Нельзя удалить завершённый или оплаченный заказ');
  }
 }
 if(k==='order_items'||k==='payments'){
  const order=active(app,'orders',r.getString('order'));
  if(!order)errors.order='Сначала восстановите заказ';
  if(!superuser&&role!=='manager'&&!removed&&!restored)fail(403,'Изменения доступны менеджеру');
  if(order&&!restored&&order.getString('status')!==(k==='order_items'?'draft':'agreed'))fail(409,k==='order_items'?'Состав изменяется только в черновике':'Оплаты изменяются у согласованного заказа');
  if(!creating&&r.getString('order')!==old.getString('order'))errors.order='Нельзя переносить запись в другой заказ';
  if(k==='order_items'&&!active(app,'cars',r.getString('car')))errors.car='Выберите действующий автомобиль';
  if(k==='payments'){
   validDate(r,'date',errors,true);if(r.getString('date').slice(0,10)>today())errors.date='Дата не позднее сегодняшней';
   const amounts=total(app,r.getString('order'),r.id);if(!r.getString('deletedAt')&&r.getString('status')==='confirmed'&&r.getInt('amountMinor')>amounts.sum-amounts.paid)errors.amount='Сумма превышает остаток к оплате';
  }
 }
 if(Object.keys(errors).length)fail(422,'Проверьте поля формы',errors);
}
function write(e,creating){
 e.app.runInTransaction(tx=>{e.app=tx;const old=e.record.original();validate(e,creating);e.next();
  if(e.record.collection().name==='users'&&!creating&&(e.record.getString('role')!==old.getString('role')||e.record.getBool('active')!==old.getBool('active')||e.record.getString('deletedAt')!==old.getString('deletedAt'))){for(const session of rows(tx,'refresh_sessions','user={:id}',{id:e.record.id}))tx.delete(session);}
 });
}
function remove(e){e.app.runInTransaction(tx=>{e.app=tx;const r=e.record,k=r.collection().name;if(!e.hasSuperuserAuth()){
 if(e.auth?.id===r.id&&k==='users')fail(409,'Нельзя удалить собственную учётную запись');
 if(k!=='driver_licenses'&&!r.getString('deletedAt'))fail(409,'Сначала переместите запись в удалённые');
 if(k==='users'&&r.getString('role')==='administrator'&&!exists(tx,'users','id!={:id} && role="administrator" && active=true && deletedAt=""',{id:r.id}))fail(409,'Нужен действующий администратор');
 }if(dependent(tx,k,r.id,true))fail(409,'Сначала удалите связанные записи');e.next();});}
function session(app,user,existing){
 if(!user.getBool('active')||user.getString('deletedAt'))fail(401,'Учётная запись недоступна');
 const refresh=$security.randomString(64),r=existing||new Record(app.findCollectionByNameOrId('refresh_sessions'));
 if(!existing){r.set('user',user.id);r.set('expiresAt',new Date(Date.now()+8*3600000).toISOString());}
 r.set('refreshHash',$security.sha256(refresh));app.save(r);
 return {accessToken:user.newAuthToken(),refreshToken:refresh,accessExpiresAt:new Date(Date.now()+user.collection().authToken.duration*1000).toISOString(),sessionExpiresAt:r.getString('expiresAt'),user:account(user)};
}
function auth(e,action){
 const body=e.requestInfo().body||{},app=e.app;
 if(action==='me'){if(!e.auth||!e.auth.getBool('active')||e.auth.getString('deletedAt'))fail(401,'Требуется вход');return e.json(200,{user:account(e.auth)});}
 if(action==='register'){
  if(!/^(?=.{8,128}$)(?=.*\d)(?=.*[^A-Za-z0-9]).+$/.test(body.password||''))fail(422,'Проверьте пароль',{password:'От 8 до 128 символов, цифра и специальный символ'});
  const r=new Record(app.findCollectionByNameOrId('users'));r.load({name:body.name,email:body.email,password:body.password,passwordConfirm:body.password,legacyId:nextId(app,'users'),role:'customer',active:true,emailVisibility:true});
  if((body.name||'').trim().length<2)fail(422,'Проверьте имя',{name:'От 2 до 80 символов'});
  try{app.save(r);}catch(err){throw new ApiError(422,'Проверьте поля регистрации',err);}
  return e.json(201,{user:account(r)});
 }
 if(action==='login'){
  let user;try{user=app.findAuthRecordByEmail('users',String(body.email||'').trim());}catch(_){fail(401,'Неверная почта или пароль');}
  if(!user.validatePassword(String(body.password||'')))fail(401,'Неверная почта или пароль');
  return e.json(200,session(app,user));
 }
 if(action==='refresh'||action==='logout'){
  let result;app.runInTransaction(tx=>{
   let r;try{r=tx.findFirstRecordByData('refresh_sessions','refreshHash',$security.sha256(String(body.refreshToken||'')));}catch(_){if(action==='logout')return;fail(401,'Сессия истекла');}
   const user=tx.findRecordById('users',r.getString('user'));
   if(action==='logout'){tx.delete(r);user.refreshTokenKey();tx.save(user);return;}
   if(new Date(r.getString('expiresAt').replace(' ','T'))<=new Date())fail(401,'Сессия истекла');
   result=session(tx,user,r);
  });return action==='logout'?e.noContent(204):e.json(200,result);
 }
}
module.exports={fail,write,remove,auth,account};
