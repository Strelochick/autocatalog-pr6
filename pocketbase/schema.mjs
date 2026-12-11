// PocketBase 0.40.x collection definitions. No custom HTTP server.
const signed = '@request.auth.id != "" && @request.auth.active = true && @request.auth.deletedAt = ""';
const staff = `${signed} && (@request.auth.role = "manager" || @request.auth.role = "administrator")`;
const admin = `${signed} && @request.auth.role = "administrator"`;
const manager = `${signed} && @request.auth.role = "manager"`;
const text = (name, max=200, required=false) => ({name,type:'text',max,required});
const number = (name,min=0,max=2147483647) => ({name,type:'number',min,max,onlyInt:true});
const relation = (name,collectionId,required=false,maxSelect=1) => ({name,type:'relation',collectionId,required,maxSelect,cascadeDelete:false});
const select = (name,values) => ({name,type:'select',values,maxSelect:1,required:true});
const common = () => [number('legacyId',1),{name:'deletedAt',type:'date'}];
const ids = Object.fromEntries(['users','manufacturers','categories','models','cars','customers','driver_licenses','orders','order_items','payments'].map((n,i)=>[n,`ac${String(i+1).padStart(13,'0')}`]));
const base = (name,fields,extra={}) => ({id:ids[name],name,type:'base',fields:[...common(),...fields],listRule:signed,viewRule:signed,createRule:staff,updateRule:`${staff} && (@request.body.deletedAt:changed = false || @request.auth.role = "administrator")`,deleteRule:admin,indexes:[`CREATE UNIQUE INDEX idx_${name}_legacy ON ${name} (legacyId)`],...extra});
export const collections = [
  {id:ids.users,name:'users',type:'auth',fields:[...common(),text('name',100,true),select('role',['customer','manager','administrator']),{name:'active',type:'bool'}],
    listRule:`${signed} && (id = @request.auth.id || @request.auth.role = "administrator" || (@request.auth.role = "manager" && role = "manager"))`,
    viewRule:`${signed} && (id = @request.auth.id || @request.auth.role = "administrator" || (@request.auth.role = "manager" && role = "manager"))`,
    createRule:`${admin} || (@request.auth.id = "" && @request.body.role = "customer" && @request.body.active = true && @request.body.deletedAt:isset = false)`,
    updateRule:`${admin} || (${signed} && id = @request.auth.id && @request.body.role:changed = false && @request.body.active:changed = false && @request.body.deletedAt:changed = false && @request.body.legacyId:changed = false)`,
    deleteRule:`${admin} && id != @request.auth.id`,manageRule:admin,
    authRule:'active = true && deletedAt = ""',passwordAuth:{enabled:true,identityFields:['email']},authToken:{duration:172800},
    indexes:['CREATE UNIQUE INDEX idx_users_legacy ON users (legacyId)']},
  base('manufacturers',[text('name',100,true),text('country',100,true),number('foundationYear',1800,2100),text('description',2000),text('logoUrl',1000)]),
  base('categories',[text('name',100,true),text('description',2000)]),
  base('models',[relation('manufacturer',ids.manufacturers,true),text('name',150,true),number('productionStartYear',1886,2100),number('productionEndYear',0,2100),relation('categories',ids.categories,false,100),text('description',2000)]),
  base('cars',[relation('manufacturer',ids.manufacturers,true),relation('carModel',ids.models,true),text('brand',100,true),text('model',150,true),text('vin',17,true),number('year',1886,2100),number('bodyTypeId',1,20),{name:'price',type:'number',min:0.01,max:9999999999.99},number('horsepower',1,3000),number('mileage',0,2000000),text('engine',100),{name:'engineVolume',type:'number',min:0,max:20},text('transmission',100),text('fuelType',100),text('color',100),text('description',3000),text('imageUrl',1500),text('imageCredit',1500)],{indexes:['CREATE UNIQUE INDEX idx_cars_legacy ON cars (legacyId)','CREATE UNIQUE INDEX idx_cars_vin ON cars (vin)']}),
  base('customers',[relation('user',ids.users),text('firstName',100,true),text('lastName',100,true),text('patronymic',100),{name:'email',type:'email',required:true},text('phone',30),text('address',300),{name:'birthDate',type:'date'}],{
    listRule:`${staff} || (${signed} && user = @request.auth.id && deletedAt = "")`,viewRule:`${staff} || (${signed} && user = @request.auth.id && deletedAt = "")`,
    updateRule:`${staff} || (${signed} && user = @request.auth.id && deletedAt = "" && @request.body.user:changed = false && @request.body.legacyId:changed = false && @request.body.deletedAt:changed = false)`,
    indexes:['CREATE UNIQUE INDEX idx_customers_legacy ON customers (legacyId)','CREATE UNIQUE INDEX idx_customers_user ON customers (user) WHERE user != ""']}),
  base('driver_licenses',[relation('customer',ids.customers,true),text('number',20,true),{name:'issueDate',type:'date'},{name:'expiryDate',type:'date'},{name:'categories',type:'json'}],{listRule:staff,viewRule:staff,indexes:['CREATE UNIQUE INDEX idx_license_legacy ON driver_licenses (legacyId)','CREATE UNIQUE INDEX idx_license_customer ON driver_licenses (customer)','CREATE UNIQUE INDEX idx_license_number ON driver_licenses (number)']}),
  base('orders',[text('number',40,true),relation('customer',ids.customers,true),relation('manager',ids.users,true),{name:'date',type:'date',required:true},select('status',['draft','agreed','completed','cancelled']),text('comment',1000)],{
    listRule:`${staff} || (${signed} && customer.user = @request.auth.id && deletedAt = "")`,viewRule:`${staff} || (${signed} && customer.user = @request.auth.id && deletedAt = "")`,
    createRule:`${manager} && @request.body.status = "draft" && @request.body.manager.active = true && @request.body.manager.role = "manager" && @request.body.deletedAt:isset = false`,
    updateRule:`(${manager} && deletedAt = "" && @request.body.deletedAt:changed = false && @request.body.customer:changed = false && @request.body.manager:changed = false && @request.body.number:changed = false) || ${admin}`,
    indexes:['CREATE UNIQUE INDEX idx_orders_legacy ON orders (legacyId)','CREATE UNIQUE INDEX idx_orders_number ON orders (number)']}),
  base('order_items',[relation('order',ids.orders,true),relation('car',ids.cars,true),number('priceMinor',1,999999999999),number('discountBasisPoints',0,1000)],{
    listRule:`${staff} || (${signed} && order.customer.user = @request.auth.id && order.deletedAt = "" && deletedAt = "")`,viewRule:`${staff} || (${signed} && order.customer.user = @request.auth.id && order.deletedAt = "" && deletedAt = "")`,
    createRule:`${manager} && @request.body.order.status = "draft" && @request.body.order.deletedAt = "" && @request.body.car.deletedAt = ""`,
    updateRule:`(${manager} && order.status = "draft" && order.deletedAt = "" && @request.body.order:changed = false && @request.body.car:changed = false) || ${admin}`,
    indexes:['CREATE UNIQUE INDEX idx_items_legacy ON order_items (legacyId)','CREATE UNIQUE INDEX idx_items_car ON order_items ("order",car) WHERE deletedAt = ""']}),
  base('payments',[relation('order',ids.orders,true),number('amountMinor',1,999999999999),{name:'date',type:'date',required:true},select('method',['bankTransfer','card','cash']),select('status',['pending','confirmed','cancelled']),text('comment',1000)],{
    listRule:`${staff} || (${signed} && order.customer.user = @request.auth.id && order.deletedAt = "" && deletedAt = "")`,viewRule:`${staff} || (${signed} && order.customer.user = @request.auth.id && order.deletedAt = "" && deletedAt = "")`,
    createRule:`${manager} && @request.body.order.status = "agreed" && @request.body.order.deletedAt = ""`,
    updateRule:`(${manager} && order.status = "agreed" && order.deletedAt = "" && @request.body.order:changed = false) || ${admin}`}),
];
