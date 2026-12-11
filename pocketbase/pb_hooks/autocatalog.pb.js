/// <reference path="../pb_data/types.d.ts" />
const kinds=['users','manufacturers','categories','models','cars','customers','driver_licenses','orders','order_items','payments'];
routerUse(e=>{try{return e.next();}catch(err){if(err.status===400&&err.data&&Object.keys(err.data).length)return e.json(422,{message:'Проверьте поля формы',data:err.data});throw err;}});
onRecordCreateRequest(e=>require(`${__hooks}/domain.js`).write(e,true),...kinds);
onRecordUpdateRequest(e=>require(`${__hooks}/domain.js`).write(e,false),...kinds);
onRecordDeleteRequest(e=>require(`${__hooks}/domain.js`).remove(e),...kinds);
routerAdd('GET','/api/__health',e=>e.json(200,{status:'ok',service:'AutoCatalog',backend:'PocketBase',version:'0.40.6',features:['orders','accounts','contacts']}));
routerAdd('POST','/api/auth/register',e=>require(`${__hooks}/domain.js`).auth(e,'register'));
routerAdd('POST','/api/auth/login',e=>require(`${__hooks}/domain.js`).auth(e,'login'));
routerAdd('POST','/api/auth/refresh',e=>require(`${__hooks}/domain.js`).auth(e,'refresh'));
routerAdd('POST','/api/auth/logout',e=>require(`${__hooks}/domain.js`).auth(e,'logout'));
routerAdd('GET','/api/auth/me',e=>require(`${__hooks}/domain.js`).auth(e,'me'),$apis.requireAuth('users'));
