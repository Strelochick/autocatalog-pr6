// Local AutoCatalog REST API. Developed for this project with user approval.
'use strict';
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { randomUUID, randomBytes, scryptSync, timingSafeEqual, createHash } = require('node:crypto');
const {createSalesApi}=require('./api/sales');

const kinds = ['cars', 'manufacturers', 'models', 'categories', 'customers'];
const clone = value => structuredClone(value);
class HttpError extends Error {
  constructor(status, message, errors) { super(message); this.status = status; this.errors = errors; }
}
function createApi({ dataFile = path.join(__dirname, 'api/data/catalog.json'), authFile = path.join(__dirname, 'api/data/auth.json'), origin = 'http://localhost:5555', log = console.log, ttlSeconds = 900, maxSessionSeconds = 8 * 60 * 60 } = {}) {
  const seed = JSON.parse(fs.readFileSync(path.join(__dirname, 'api/seed.json'), 'utf8'));
  let db = fs.existsSync(dataFile) ? JSON.parse(fs.readFileSync(dataFile, 'utf8')) : {
    version: 1, entities: seed,
    nextIds: Object.fromEntries(kinds.map(k => [k, Math.max(0, ...seed[k].map(r => r.id)) + 1])),
  };
  if (db.version !== 1 || kinds.some(k => !Array.isArray(db.entities[k]) || !Number.isSafeInteger(db.nextIds[k]))) throw Error('Invalid persisted API database. Restore a backup; no automatic reset was performed.');
  const hash = token => createHash('sha256').update(token).digest('hex');
  const passwordHash = (password, salt = randomBytes(16).toString('hex')) => ({ salt, digest: scryptSync(password, salt, 64).toString('hex') });
  const verifyPassword = (password, stored) => {
    const actual = scryptSync(password, stored.salt, 64), expected = Buffer.from(stored.digest, 'hex');
    return actual.length === expected.length && timingSafeEqual(actual, expected);
  };
  const demo = [
    ['client@example.test','Клиент AutoCatalog','customer','Client123!'],
    ['manager@example.test','Менеджер AutoCatalog','manager','Manager123!'],
    ['admin@example.test','Администратор AutoCatalog','administrator','Admin123!'],
  ];
  let auth = fs.existsSync(authFile) ? JSON.parse(fs.readFileSync(authFile, 'utf8')) : {
    version: 1, nextUserId: 4, users: demo.map(([email,name,role,password],i) => ({id:i+1,email,name,role,password:passwordHash(password),createdAt:new Date().toISOString()})), sessions: [],
  };
  if (auth.version !== 1 || !Array.isArray(auth.users) || !Array.isArray(auth.sessions) || !Number.isSafeInteger(auth.nextUserId)) throw Error('Invalid auth database. Restore a backup; no automatic reset was performed.');
  function persistAuth(next) {
    fs.mkdirSync(path.dirname(authFile), { recursive: true });
    const temp = `${authFile}.${randomUUID()}.tmp`;
    fs.writeFileSync(temp, JSON.stringify(next, null, 2), { mode: 0o600 });
    try { fs.renameSync(temp, authFile); } catch (error) { fs.rmSync(temp, { force: true }); throw error; }
    auth = next;
  }
  if (!fs.existsSync(authFile)) persistAuth(auth);
  const userView = user => ({id:user.id,email:user.email,name:user.name,role:user.role});
  const issueSession = user => {
    const now = Date.now(), sessionId = randomUUID();
    const accessToken = randomBytes(32).toString('base64url'), refreshToken = randomBytes(48).toString('base64url');
    const session = {id:sessionId,userId:user.id,accessHash:hash(accessToken),refreshHash:hash(refreshToken),accessExpiresAt:now+ttlSeconds*1000,createdAt:now,expiresAt:now+maxSessionSeconds*1000};
    const next = clone(auth); next.sessions = next.sessions.filter(s=>s.userId!==user.id || s.expiresAt>now); next.sessions.push(session); persistAuth(next);
    return {accessToken,refreshToken,accessExpiresAt:new Date(session.accessExpiresAt).toISOString(),sessionExpiresAt:new Date(session.expiresAt).toISOString(),user:userView(user)};
  };
  const findBearer = req => {
    const match = /^Bearer\s+(.+)$/i.exec(req.headers.authorization || '');
    if (!match) return null;
    const tokenHash=hash(match[1]), now=Date.now();
    const session=auth.sessions.find(s=>s.accessHash===tokenHash && s.accessExpiresAt>now && s.expiresAt>now);
    const user=session && auth.users.find(u=>u.id===session.userId);
    return user ? {session,user} : null;
  };
  const requireAuth = req => { const principal=findBearer(req); if (!principal) throw new HttpError(401,'Войдите в систему или обновите сессию'); return principal; };
  const requireRole = (principal, roles) => { if (!roles.includes(principal.user.role)) throw new HttpError(403,'Недостаточно прав для этой операции'); };
  const rows = k => db.entities[k];
  const find = (k, id) => rows(k).find(r => r.id === id);
  const active = (k, id) => find(k, id)?.deletedAt === null;
  function persist(next) {
    fs.mkdirSync(path.dirname(dataFile), { recursive: true });
    const temp = `${dataFile}.${randomUUID()}.tmp`;
    fs.writeFileSync(temp, JSON.stringify(next, null, 2));
    try { fs.renameSync(temp, dataFile); } catch (error) { fs.rmSync(temp, { force: true }); throw error; }
    db = next;
  }
  if (!fs.existsSync(dataFile)) persist(db);
  if(!db.sales){const next=clone(db);next.sales={orders:[],items:[],payments:[]};persist(next);}
  if(!['orders','items','payments'].every(k=>Array.isArray(db.sales[k])))throw Error('Invalid sales database; no reset performed.');
  const salesApi=createSalesApi({getDb:()=>db,getUsers:()=>auth.users,persist,body,send,HttpError});
  function blocked(k, id) {
    const refs = [];
    const count = (target, predicate, label) => { const n = rows(target).filter(predicate).length; if (n) refs.push(`${label}: ${n}`); };
    if (k === 'manufacturers') { count('models', r => r.manufacturerId === id, 'моделей'); count('cars', r => r.manufacturerId === id, 'автомобилей'); }
    if (k === 'models') count('cars', r => r.modelId === id, 'автомобилей');
    if (k === 'categories') count('models', r => r.categoryIds.includes(id), 'моделей');
    if(k==='customers'&&db.sales.orders.some(o=>o.customer===String(id)))refs.push('заказы клиента');
    if(k==='cars'&&db.sales.items.some(i=>i.car===String(id)))refs.push('позиции заказов');
    if (refs.length) throw new HttpError(409, `Удаление запрещено: связаны ${refs.join(', ')} (включая удалённые записи).`);
  }
  const year = () => new Date().getFullYear();
  const age = value => {
    const d = new Date(value), now = new Date();
    return now.getFullYear() - d.getFullYear() - (now.getMonth() < d.getMonth() || now.getMonth() === d.getMonth() && now.getDate() < d.getDate() ? 1 : 0);
  };
  function validate(k, d, id) {
    const e = {};
    const text = (key, min, max, required = true) => {
      if (d[key] === undefined || d[key] === null) d[key] = '';
      if (typeof d[key] !== 'string') { e[key] = 'Ожидается текст'; return; }
      d[key] = d[key].trim();
      if ((required || d[key]) && (d[key].length < min || d[key].length > max)) e[key] = `Длина: от ${min} до ${max} символов`;
    };
    const num = (key, min, max, optional = false, integer = true) => {
      if (optional && (d[key] == null || d[key] === '')) { d[key] = null; return; }
      if (d[key] == null || d[key] === '' || typeof d[key] === 'boolean' || !['number','string'].includes(typeof d[key])) { e[key] = 'Укажите число'; return; }
      const n = Number(String(d[key]).replace(',', '.'));
      if (!Number.isFinite(n) || integer && !Number.isSafeInteger(n) || n < min || n > max) e[key] = `Число от ${min} до ${max}`; else d[key] = n;
    };
    const unique = (key, predicate = () => true) => { if (rows(k).some(r => r.id !== id && predicate(r) && String(r[key]).trim().toLowerCase() === String(d[key]).trim().toLowerCase())) e[key] = 'Значение уже используется на сервере (включая удалённые записи)'; };
    const relation = (key, target) => { num(key, 1, Number.MAX_SAFE_INTEGER); if (!e[key] && !active(target, d[key])) e[key] = 'Связанная запись отсутствует или удалена'; };
    const url = key => { if (d[key] && !/^https?:\/\/[^\s/]+(?:\/[^\s]*)?$/i.test(d[key])) e[key] = 'Укажите URL http:// или https://'; };
    text('description', 0, 4000, false);
    if (k === 'cars') {
      relation('manufacturerId', 'manufacturers'); relation('modelId', 'models');
      if (find('models', d.modelId)?.manufacturerId !== d.manufacturerId) e.modelId = 'Модель не соответствует производителю';
      text('vin', 17, 17); d.vin = d.vin.toUpperCase();
      if (!/^[A-HJ-NPR-Z0-9]{17}$/.test(d.vin)) e.vin = 'VIN: 17 латинских букв и цифр, без I, O, Q';
      unique('vin'); num('year', 1886, year() + 1); num('bodyTypeId', 1, 7);
      text('engine', 1, 100); num('engineVolume', d.fuelType === 'Электричество' ? 0 : .1, 20, d.fuelType === 'Электричество', false);
      num('horsepower', 1, 3000); num('mileage', 0, 2000000); text('color', 1, 60); num('price', .01, 10000000000, false, false);
      if (!['Бензин','Дизель','Гибрид','Электричество'].includes(d.fuelType)) e.fuelType = 'Выберите тип топлива';
      if (!['Автоматическая','Механическая','Роботизированная','Вариатор','Редуктор'].includes(d.transmission)) e.transmission = 'Выберите коробку передач';
      text('imageUrl', 0, 2000, false); if (!d.imageUrl.startsWith('assets/cars/')) url('imageUrl');
    }
    if (k === 'manufacturers') {
      text('name', 2, 100); unique('name'); text('country', 2, 100); num('foundationYear', 1600, year());
      text('website', 0, 2000, false); url('website'); text('logo', 0, 2000, false);
    }
    if (k === 'models') {
      relation('manufacturerId', 'manufacturers'); text('name', 1, 100);
      unique('name', r => r.manufacturerId === d.manufacturerId);
      num('productionStartYear', 1886, year() + 1); num('productionEndYear', d.productionStartYear, year() + 1, true);
      if (!Array.isArray(d.categoryIds) || !d.categoryIds.length || d.categoryIds.some(v => !Number.isSafeInteger(v) || !active('categories', v))) e.categoryIds = 'Выберите существующие активные категории';
      else d.categoryIds = [...new Set(d.categoryIds)];
      if (rows('cars').some(c => c.modelId === id && c.manufacturerId !== d.manufacturerId)) e.manufacturerId = 'Нельзя менять производителя модели со связанными автомобилями';
    }
    if (k === 'categories') { text('name', 2, 100); unique('name'); }
    if (k === 'customers') {
      text('firstName', 2, 60); text('lastName', 2, 60); text('patronymic', 0, 60, false); text('address', 0, 300, false);
      text('email', 3, 254); if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(d.email)) e.email = 'Некорректный email'; unique('email');
      text('phone', 7, 30); if (!/^\+?[\d\s()\-]+$/.test(d.phone) || d.phone.replace(/\D/g,'').length < 7 || d.phone.replace(/\D/g,'').length > 15) e.phone = 'Некорректный телефон';
      if (!validDate(d.birthDate) || age(d.birthDate) < 18 || new Date(d.birthDate).getFullYear() < 1900) e.birthDate = 'Клиент должен быть старше 18 лет, дата от 1900 года';
      if (d.driverLicense != null) {
        const l = d.driverLicense;
        if (typeof l !== 'object' || Array.isArray(l)) e['license.number'] = 'Некорректное удостоверение';
        else {
          if (typeof l.number !== 'string' || l.number.trim().length < 6 || l.number.trim().length > 30) e['license.number'] = 'Номер: от 6 до 30 символов';
          else { l.number = l.number.trim(); if (rows('customers').some(c => c.id !== id && c.driverLicense?.number.toLowerCase() === l.number.toLowerCase())) e['license.number'] = 'Номер удостоверения уже используется на сервере'; }
          if (!validDate(l.issueDate) || new Date(l.issueDate) > new Date() || new Date(l.issueDate) < new Date(d.birthDate)) e['license.issueDate'] = 'Некорректная дата выдачи';
          if (!validDate(l.expiryDate) || new Date(l.expiryDate) <= new Date(l.issueDate)) e['license.expiryDate'] = 'Окончание должно быть позднее выдачи';
          if (!Array.isArray(l.categories) || !l.categories.length || l.categories.some(c => !['A','A1','B','B1','BE','C','C1','CE','D','D1','DE','M'].includes(c))) e['license.categories'] = 'Выберите водительские категории';
          if (l.customerId != null && l.customerId !== id) e['license.number'] = 'Удостоверение принадлежит другому клиенту';
        }
      }
    }
    if (Object.keys(e).length) throw new HttpError(422, 'Проверьте поля формы.', e);
  }
  function validDate(value) {
    if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}(?:T.*)?$/.test(value)) return false;
    const d = new Date(value); return !isNaN(d) && d.toISOString().slice(0,10) === value.slice(0,10);
  }
  function list(k, p) {
    const needle = (p.get('search') || '').trim().toLowerCase();
    let result = rows(k).filter(r => {
      if (p.get('includeDeleted') !== 'true' && r.deletedAt) return false;
      if (needle && !Object.values(r).filter(v => typeof v === 'string').join(' ').toLowerCase().includes(needle)) return false;
      for (const key of ['manufacturerId','modelId','bodyTypeId']) if (p.has(key) && r[key] !== Number(p.get(key))) return false;
      if (p.has('categoryId') && !r.categoryIds?.includes(Number(p.get('categoryId')))) return false;
      if (p.has('country') && r.country !== p.get('country')) return false;
      const y = k === 'models' ? r.productionStartYear : k === 'manufacturers' ? r.foundationYear : r.year;
      if (p.has('yearFrom') && y < Number(p.get('yearFrom')) || p.has('yearTo') && y > Number(p.get('yearTo'))) return false;
      if (p.has('priceFrom') && r.price < Number(p.get('priceFrom')) || p.has('priceTo') && r.price > Number(p.get('priceTo'))) return false;
      if (p.has('hasModels')) {
        const has = rows('models').some(m => !m.deletedAt && (k === 'categories' ? m.categoryIds.includes(r.id) : m.manufacturerId === r.id));
        if (has !== (p.get('hasModels') === 'true')) return false;
      }
      const license = p.get('license'), l = r.driverLicense;
      if (license === 'none' && l || license === 'any' && !l) return false;
      if (['valid','expired'].includes(license) && (!l || (new Date(l.expiryDate) < new Date()) !== (license === 'expired'))) return false;
      const a = age(r.birthDate);
      if (p.get('age') === '18-29' && !(a >= 18 && a < 30) || p.get('age') === '30-59' && !(a >= 30 && a < 60) || p.get('age') === '60+' && a < 60) return false;
      return true;
    });
    const allowedSorts = { cars:['brand','model','year','price','horsepower'], manufacturers:['name','country','foundationYear'], models:['name','productionStartYear'], categories:['name'], customers:['name','email','birthDate'] };
    const [field = k === 'cars' ? 'brand' : 'name', direction = 'asc'] = (p.get('sort') || '').split(',').filter(Boolean);
    if (!allowedSorts[k].includes(field) || !['asc','desc'].includes(direction)) throw new HttpError(422, 'Некорректная сортировка', {sort:'Неподдерживаемая сортировка'});
    const value = r => k === 'customers' && field === 'name' ? `${r.lastName} ${r.firstName}` : r[field] ?? '';
    result.sort((a,b) => { const x = value(a), y = value(b); const order = typeof x === 'number' && typeof y === 'number' ? x-y : String(x).localeCompare(String(y),'ru',{sensitivity:'base'}); return (order || a.id-b.id) * (direction === 'desc' ? -1 : 1); });
    const page = Number(p.get('page') || 1), size = Number(p.get('size') || 10);
    if (!Number.isSafeInteger(page) || page < 1 || ![10,25,50].includes(size)) throw new HttpError(422, 'Некорректная страница', {page:'Страница >= 1, размер 10/25/50'});
    const total = result.length, actual = Math.min(page, Math.max(1, Math.ceil(total/size)));
    return {items:result.slice((actual-1)*size,actual*size),page:actual,size,total};
  }
  function send(res,status,body) { res.writeHead(status, {'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store'}); res.end(status === 204 ? undefined : JSON.stringify(body)); }
  async function body(req) {
    let input = ''; for await (const chunk of req) { input += chunk; if (Buffer.byteLength(input) > 1048576) throw new HttpError(413,'Слишком большой запрос'); }
    try { const d = JSON.parse(input || '{}'); if (!d || typeof d !== 'object' || Array.isArray(d)) throw Error(); return d; } catch { throw new HttpError(400,'Ожидается объект JSON'); }
  }
  const server = http.createServer(async (req,res) => {
    const url = new URL(req.url,'http://localhost');
    const started = Date.now();
    res.on('finish', () => log(`${req.method} ${url.pathname} params=[${[...url.searchParams.keys()].join(',')}] ${res.statusCode} ${Date.now()-started}ms`));
    res.setHeader('Vary','Origin');
    if (req.headers.origin === origin) res.setHeader('Access-Control-Allow-Origin',origin);
    res.setHeader('Access-Control-Allow-Methods','GET,POST,PUT,PATCH,DELETE,OPTIONS');
    res.setHeader('Access-Control-Allow-Headers','Content-Type,Authorization');
    if (req.method === 'OPTIONS') { res.writeHead(req.headers.origin && req.headers.origin !== origin ? 403 : 204); res.end(); return; }
    try {
      if (!url.pathname.startsWith('/api/')) throw new HttpError(404,'Ресурс не найден');
      if (req.headers.origin && req.headers.origin !== origin) throw new HttpError(403,'Origin не разрешён сервером');
      const delay = Math.min(10000, Math.max(0,Number(url.searchParams.get('__delay')) || 0));
      if (delay) await new Promise(resolve => setTimeout(resolve,delay));
      if (res.destroyed) return;
      if (url.searchParams.has('__fail')) { const s = Number(url.searchParams.get('__fail')); if (s >= 400 && s <= 599) throw new HttpError(s,`Диагностическая ошибка HTTP ${s}`); }
      if (url.pathname === '/api/__health' && req.method === 'GET') return send(res,200,{status:'ok',service:'AutoCatalog',version:2,features:['orders']});
      if (url.pathname === '/api/auth/register' && req.method === 'POST') {
        const d=await body(req), email=String(d.email||'').trim().toLowerCase(), name=String(d.name||'').trim(), password=String(d.password||'');
        const errors={};
        if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length>254) errors.email='Укажите корректный адрес электронной почты';
        if (auth.users.some(u=>u.email===email)) errors.email='Этот адрес уже зарегистрирован';
        if (name.length<2 || name.length>80) errors.name='Имя должно содержать от 2 до 80 символов';
        if (password.length<8 || !/\d/.test(password) || !/[^A-Za-z0-9]/.test(password)) errors.password='Нужно не менее 8 символов, цифра и специальный символ';
        if (Object.keys(errors).length) throw new HttpError(422,'Проверьте поля формы',errors);
        const user={id:auth.nextUserId,email,name,role:'customer',password:passwordHash(password),createdAt:new Date().toISOString()};
        const next=clone(auth);next.nextUserId++;next.users.push(user);persistAuth(next);
        return send(res,201,{user:userView(user)});
      }
      if (url.pathname === '/api/auth/login' && req.method === 'POST') {
        const d=await body(req), email=String(d.email||'').trim().toLowerCase(), user=auth.users.find(u=>u.email===email);
        if (!user || !verifyPassword(String(d.password||''),user.password)) throw new HttpError(401,'Неверный адрес электронной почты или пароль');
        return send(res,200,issueSession(user));
      }
      if (url.pathname === '/api/auth/refresh' && req.method === 'POST') {
        const d=await body(req), token=String(d.refreshToken||''), tokenHash=hash(token), now=Date.now();
        const old=auth.sessions.find(s=>s.refreshHash===tokenHash && s.expiresAt>now);
        const user=old && auth.users.find(u=>u.id===old.userId);
        if (!old || !user) throw new HttpError(401,'Сессия истекла. Войдите снова');
        const accessToken=randomBytes(32).toString('base64url'),refreshToken=randomBytes(48).toString('base64url');
        const next=clone(auth),session=next.sessions.find(s=>s.id===old.id);
        session.accessHash=hash(accessToken);session.refreshHash=hash(refreshToken);session.accessExpiresAt=Math.min(now+ttlSeconds*1000,session.expiresAt);
        persistAuth(next);
        return send(res,200,{accessToken,refreshToken,accessExpiresAt:new Date(session.accessExpiresAt).toISOString(),sessionExpiresAt:new Date(session.expiresAt).toISOString(),user:userView(user)});
      }
      if (url.pathname === '/api/auth/logout' && req.method === 'POST') {
        const d=await body(req), refreshHash=hash(String(d.refreshToken||''));
        const session=auth.sessions.find(s=>s.refreshHash===refreshHash);
        if (!session) throw new HttpError(401,'Сессия уже завершена');
        const next=clone(auth);next.sessions=next.sessions.filter(s=>s.id!==session.id);persistAuth(next);return send(res,204);
      }
      if (url.pathname.startsWith('/api/auth/')) {
        const principal = url.pathname === '/api/auth/me' && req.method === 'GET' || url.pathname === '/api/auth/users' && req.method === 'GET' || /^\/api\/auth\/users\/\d+\/role$/.test(url.pathname) && req.method === 'PATCH' ? requireAuth(req) : null;
        if (url.pathname === '/api/auth/me' && req.method === 'GET') return send(res,200,{user:userView(principal.user)});
        if (url.pathname === '/api/auth/users' && req.method === 'GET') { requireRole(principal,['administrator']);return send(res,200,{items:auth.users.map(userView)}); }
        const roleMatch=/^\/api\/auth\/users\/(\d+)\/role$/.exec(url.pathname);
        if (roleMatch && req.method === 'PATCH') {
          requireRole(principal,['administrator']);
          const id=Number(roleMatch[1]),d=await body(req),target=auth.users.find(u=>u.id===id),allowed=['customer','manager','administrator'];
          if (!target) throw new HttpError(404,'Пользователь не найден');
          if (!allowed.includes(d.role)) throw new HttpError(422,'Недопустимая роль',{role:'Выберите customer, manager или administrator'});
          if (target.role==='administrator' && d.role!=='administrator' && auth.users.filter(u=>u.role==='administrator').length===1) throw new HttpError(409,'Нельзя снять роль последнего администратора');
          const next=clone(auth),nextTarget=next.users.find(u=>u.id===id);nextTarget.role=d.role;persistAuth(next);
          return send(res,200,{user:userView(nextTarget)});
        }
        throw new HttpError(404,'Ресурс аутентификации не найден');
      }
      const principal=requireAuth(req);
      if(await salesApi(req,res,url,principal))return;
      if (url.pathname === '/api/overview' && req.method === 'GET') {
        requireRole(principal,['administrator']);
        return send(res,200,{
        totals:Object.fromEntries(kinds.map(k => [k,rows(k).filter(r => !r.deletedAt).length])),
        manufacturerCarCounts:Object.fromEntries(rows('manufacturers').map(m => [m.id,rows('cars').filter(c => !c.deletedAt && c.manufacturerId === m.id).length])),
        cars:rows('cars').filter(r => !r.deletedAt).slice(0,3),
        });
      }
      const [, ,k,segment,action,...rest] = url.pathname.split('/');
      if (!kinds.includes(k) || rest.length) throw new HttpError(404,'Ресурс не найден');
      const role=principal.user.role;
      if (k==='customers' && role==='customer') throw new HttpError(403,'Список клиентов доступен менеджеру и администратору');
      if (url.searchParams.get('includeDeleted')==='true' && role!=='administrator') throw new HttpError(403,'Просмотр удалённых записей доступен администратору');
      if (req.method==='POST' || req.method==='PUT' || req.method==='DELETE') {
        if (!['manager','administrator'].includes(role)) throw new HttpError(403,'Изменять каталоги может менеджер или администратор');
      }
      if ((url.searchParams.get('hard')==='true' || action==='restore') && role!=='administrator') throw new HttpError(403,'Физическое удаление и восстановление доступны администратору');
      if (segment === 'lookup' && req.method === 'GET' && !action && ['manufacturers','models','categories'].includes(k)) return send(res,200,{items:rows(k).filter(r=>role==='administrator' || !r.deletedAt)});
      if (!segment && req.method === 'GET') return send(res,200,list(k,url.searchParams));
      if (segment === 'bulk-delete' && req.method === 'POST' && !action) {
        const d = await body(req);
        if (!Array.isArray(d.ids) || !d.ids.length || d.ids.some(id => !Number.isSafeInteger(id) || id <= 0)) throw new HttpError(422,'Некорректный список ID',{ids:'Укажите положительные целые ID'});
        const selected = [...new Set(d.ids)];
        for (const id of selected) { if (!find(k,id)) throw new HttpError(404,'Запись не найдена'); blocked(k,id); }
        const next = clone(db); let deleted = 0;
        for (const r of next.entities[k]) if (selected.includes(r.id) && !r.deletedAt) { r.deletedAt = new Date().toISOString(); deleted++; }
        persist(next); return send(res,200,{deleted});
      }
      const id = segment == null ? null : Number(segment);
      if (segment && (!/^\d+$/.test(segment) || !Number.isSafeInteger(id) || id < 1)) throw new HttpError(404,'Запись не найдена');
      const existing = id == null ? null : find(k,id);
      if (id != null && !existing) throw new HttpError(404,'Запись не найдена');
      if (existing?.deletedAt && role!=='administrator') throw new HttpError(403,'Просмотр удалённых записей доступен администратору');
      if (id != null && req.method === 'GET' && !action) return send(res,200,existing);
      if (id != null && req.method === 'POST' && action === 'restore') {
        // Restoring children requires active parents as well.
        if (k === 'cars' && (!active('manufacturers',existing.manufacturerId) || !active('models',existing.modelId)) || k === 'models' && (!active('manufacturers',existing.manufacturerId) || existing.categoryIds.some(c => !active('categories',c)))) throw new HttpError(409,'Сначала восстановите связанные справочники');
        const next = clone(db); next.entities[k].find(r=>r.id===id).deletedAt = null; persist(next); return send(res,204);
      }
      if (id != null && req.method === 'DELETE' && !action) {
        blocked(k,id); const next = clone(db);
        if (url.searchParams.get('hard') === 'true') next.entities[k] = next.entities[k].filter(r=>r.id!==id);
        else next.entities[k].find(r=>r.id===id).deletedAt = new Date().toISOString();
        persist(next); return send(res,204);
      }
      if (!action && (!segment && req.method === 'POST' || id != null && req.method === 'PUT')) {
        const d = await body(req); const nextId = id ?? db.nextIds[k];
        validate(k,d,id);
        const fields = {
          cars:['manufacturerId','modelId','year','vin','bodyTypeId','engine','engineVolume','horsepower','transmission','fuelType','mileage','color','price','imageUrl','description'],
          manufacturers:['name','country','foundationYear','website','logo','description'],
          models:['manufacturerId','name','productionStartYear','productionEndYear','categoryIds','description'],
          categories:['name','description'], customers:['firstName','lastName','patronymic','email','phone','birthDate','address','driverLicense','description'],
        };
        const row = Object.fromEntries(fields[k].filter(key=>d[key]!==undefined).map(key=>[key,d[key]]));
        row.id = nextId; row.deletedAt = existing?.deletedAt ?? null;
        if(k==='customers' && existing?.userId!=null)row.userId=existing.userId;
        if (k === 'cars') { row.brand = find('manufacturers',row.manufacturerId).name; row.model = find('models',row.modelId).name; row.engineVolume ??= 0; }
        if (k === 'customers') { row.driverLicense ??= null; if (row.driverLicense) { row.driverLicense = {...row.driverLicense, id:existing?.driverLicense?.id ?? nextId,customerId:nextId}; } }
        const next = clone(db); next.entities[k] = [...next.entities[k].filter(r=>r.id!==nextId),row];
        if (id == null) next.nextIds[k]++;
        if (k === 'manufacturers' || k === 'models') for (const c of next.entities.cars) {
          if (k==='manufacturers' && c.manufacturerId===nextId) c.brand=row.name;
          if (k==='models' && c.modelId===nextId) c.model=row.name;
        }
        persist(next); return send(res,id == null ? 201 : 200,row);
      }
      throw new HttpError(405,'Метод не поддерживается');
    } catch(error) {
      if (!res.headersSent && !res.destroyed) send(res,error.status || 500,{message:error.status ? error.message : 'Внутренняя ошибка сервера',...(error.errors ? {errors:error.errors} : {})});
      if (!error.status) console.error('API internal error:',error.code || error.name);
    }
  });
  return server;
}
if (require.main === module) {
  const args = process.argv.slice(2), opt = (key,fallback) => { const i = args.indexOf(key); return i < 0 ? fallback : args[i+1]; };
  const port = Number(opt('--port',process.env.PORT || '8080')), origin = opt('--origin',process.env.CORS_ORIGIN || 'http://localhost:5555'), ttlSeconds=Number(opt('--ttl','900')), maxSessionSeconds=Number(opt('--session-ttl',String(8*60*60)));
  if (!Number.isSafeInteger(ttlSeconds) || ttlSeconds<1) throw Error('--ttl должен быть целым числом секунд больше нуля');
  if (!Number.isSafeInteger(maxSessionSeconds) || maxSessionSeconds<1) throw Error('--session-ttl должен быть целым числом секунд больше нуля');
  const server = createApi({origin,dataFile:opt('--data',undefined),authFile:opt('--auth-data',undefined),ttlSeconds,maxSessionSeconds});
  server.listen(port,process.env.HOST || '127.0.0.1',()=>console.log(`AutoCatalog API http://localhost:${port}/api (origin ${origin}, access TTL ${ttlSeconds}s, max session ${maxSessionSeconds}s)`));
}
module.exports = {createApi};
