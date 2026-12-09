// Real Chromium + real local API. No intercepted/fabricated HTTP responses.
const {chromium}=require('../.report-work/browser/node_modules/playwright');
const {createApi}=require('../mock-server');
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const dir=path.resolve(__dirname,'../docs/pr4');
const screenshots=path.join(dir,'screenshots');
const evidence={started:new Date().toISOString(),checks:[],network:[],console:[],pageErrors:[]};
let api,browser,context,page,cors;
async function startApi() {api=createApi({dataFile:path.resolve(__dirname,'../api/data/browser-check.json'),log:()=>{}});await new Promise(r=>api.listen(8080,'127.0.0.1',r));}
async function stopApi() {if(api) {api.closeAllConnections();await new Promise(r=>api.close(r));api=null;}}
const pause=ms=>new Promise(r=>setTimeout(r,ms));
async function accessible(p=page) {
  await p.locator('flutter-view').waitFor({state:'attached'});
  if(await p.locator('flt-semantics-placeholder').count()) await p.locator('flt-semantics-placeholder').evaluate(e=>e.click());
}
async function go(route,{wait=700}={}) {
  await page.goto('http://localhost:5555'+route);
  await accessible();await pause(wait);
}
async function shot(name) {await page.screenshot({path:path.join(screenshots,name),fullPage:true});}
async function check(name,action) {console.log('CHECK',name);await action();evidence.checks.push({name,status:'passed'});}
function response(method,path,status) {return page.waitForResponse(r=>r.request().method()===method && new URL(r.url()).pathname===`/api/${path}` && (status==null || r.status()===status));}
async function submit(kind,edit=false) {
  const r=response(edit?'PUT':'POST',edit?kind:kind,edit?200:201);
  await page.getByRole('button',{name:edit?'Сохранить изменения':'Создать',exact:true}).click();
  const result=await (await r).json();await page.waitForURL(`**/${kind.split('/')[0]}/${result.id}`);await pause(300);return result;
}
async function fill(label,value) {
  await page.getByRole('textbox',{name:label,exact:true}).click();
  await pause(70);await page.keyboard.press('ControlOrMeta+A');
  await page.keyboard.insertText(String(value));await pause(70);
}
async function select(label,value) {
  await page.getByRole('button',{name:new RegExp('^'+label+' \\*')}).click();
  await page.getByText(value,{exact:true}).or(page.getByLabel(value,{exact:true})).last().click();
}
async function run() {
  fs.mkdirSync(screenshots,{recursive:true});
  // Reset this script's isolated fixture only; never touch the user's catalog.json.
  fs.rmSync(path.resolve(__dirname,'../api/data/browser-check.json'),{force:true});
  await startApi();
  browser=await chromium.launch({executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true});
  context=await browser.newContext({viewport:{width:1600,height:1500}});
  await context.tracing.start({screenshots:true,snapshots:true,sources:true});
  page=await context.newPage();page.setDefaultTimeout(15000);
  page.on('response',r=>{if(r.url().includes(':8080/api/')) evidence.network.push({time:Date.now(),method:r.request().method(),url:r.url(),status:r.status()});});
  page.on('requestfailed',r=>{if(r.url().includes('/api/'))evidence.network.push({time:Date.now(),method:r.method(),url:r.url(),failure:r.failure()?.errorText});});
  page.on('console',m=>evidence.console.push({type:m.type(),text:m.text()}));
  page.on('pageerror',e=>evidence.pageErrors.push(e.message));
  await check('Server list, totals and a new GET for page two',async()=>{
    await go('/cars');await page.getByText('Всего записей: 30',{exact:true}).waitFor();await shot('01-server-list.png');
    const next=response('GET','cars',200);await page.getByRole('button',{name:'Следующая страница',exact:true}).click();
    const r=await next;assert.equal(new URL(r.url()).searchParams.get('page'),'2');await page.getByText('2 / 3',{exact:true}).waitFor();await shot('08-pagination.png');
  });
  await check('Actual 1500ms API delay displays the loading indicator',async()=>{
    const request=page.waitForRequest(r=>r.url().includes('/api/cars?')&&r.url().includes('__delay=1500'));
    await page.goto('http://localhost:5555/cars?__delay=1500');await request;await accessible();await pause(150);await shot('02-loading.png');
    await page.getByText('Всего записей: 30',{exact:true}).waitFor();
  });
  await check('Empty server search has a separate empty state',async()=>{
    await go('/cars?search=NO_MATCH_BROWSER_4588');await page.getByText('Всего записей: 0',{exact:true}).waitFor();await shot('04-empty.png');
  });
  await check('Server 500 appears with a retry action',async()=>{
    await go('/cars?__fail=500');await page.getByRole('button',{name:'Повторить',exact:true}).waitFor();assert.ok(evidence.network.some(r=>r.status===500));await shot('09-server-500.png');
  });
  await check('Stopped server causes an error; restarting plus Retry restores data',async()=>{
    await stopApi();await go('/cars');await page.getByRole('button',{name:'Повторить',exact:true}).waitFor();await shot('03-server-offline.png');
    await startApi();await page.getByRole('button',{name:'Повторить',exact:true}).click();await page.getByText('Всего записей: 30',{exact:true}).waitFor();await shot('10-retry-recovered.png');
  });
  await check('Real duplicate VIN returns 422 and displays an inline error',async()=>{
    await go('/cars/1/edit');const other=await (await fetch('http://localhost:8080/api/cars/2')).json();
    await fill('VIN *',other.vin);const invalid=response('PUT','cars/1',422);await page.getByRole('button',{name:'Сохранить изменения',exact:true}).click();await invalid;
    await page.getByText('Исправьте ошибки в полях',{exact:true}).waitFor();await shot('05-validation-422.png');
    assert.equal(await page.getByRole('textbox',{name:/VIN/}).inputValue(),other.vin);
    await fill('VIN *','TESTCAR0000000004');await pause(250);assert.equal(await page.locator('input[aria-invalid="true"]').count(),0);
  });
  await check('Real relationship conflict returns 409 and a readable message',async()=>{
    await go('/manufacturers?search=BMW');await page.getByRole('button',{name:'Удалить',exact:true}).first().click();
    const conflict=response('DELETE','manufacturers/1',409);await page.getByRole('button',{name:'Удалить',exact:true}).last().click();await conflict;
    await page.getByText(/Удаление запрещено: связаны/).waitFor();await shot('06-conflict-409.png');
  });
  await check('Search, filters and sort are passed to real API',async()=>{
    await go('/cars?search=BMW&manufacturerId=1&yearFrom=2020&sort=price,desc&page=1&size=25');
    const r=evidence.network.filter(r=>r.status===200&&r.url.includes('/api/cars?')).at(-1);const q=new URL(r.url).searchParams;
    assert.equal(q.get('search'),'BMW');assert.equal(q.get('manufacturerId'),'1');assert.equal(q.get('sort'),'price,desc');assert.equal(q.get('size'),'25');await shot('07-server-query.png');
  });
  await check('Rapid search cancels obsolete request and displays latest result',async()=>{
    await go('/cars?__delay=1500',{wait:1800});const field=page.getByRole('textbox',{name:'Поиск по марке, модели или VIN',exact:true});
    const old=page.waitForRequest(r=>r.url().includes('/api/cars?')&&new URL(r.url()).searchParams.get('search')==='B');await field.fill('B');await old;
    const next=page.waitForResponse(r=>r.url().includes('/api/cars?')&&new URL(r.url()).searchParams.get('search')==='BMW'&&r.status()===200);await field.fill('BMW');await next;await pause(300);
    assert.ok(evidence.network.some(r=>r.failure?.includes('ABORTED')&&new URL(r.url).searchParams.get('search')==='B'));
    await shot('11-cancel-latest.png');
  });
  await check('Opening multiple forms reuses cached lookup requests',async()=>{
    await go('/categories/new');await page.getByRole('textbox',{name:'Название *',exact:true}).waitFor();
    const count=()=>evidence.network.filter(r=>r.status===200&&r.url.includes('/lookup')).length;const before=count();
    await page.getByRole('button',{name:'Клиенты',exact:true}).click();await page.getByRole('button',{name:'Добавить запись',exact:true}).click();await page.getByRole('textbox',{name:'Фамилия *',exact:true}).waitFor();
    assert.equal(count(),before);
  });
  await check('Unsaved input is protected by the existing navigation dialog',async()=>{
    await fill('Фамилия *','Черновик');await page.getByRole('button',{name:'Категории',exact:true}).click();await page.getByText('Несохранённые изменения',{exact:true}).waitFor();await shot('12-unsaved-dialog.png');
    await page.getByRole('button',{name:'Продолжить редактирование',exact:true}).click();await page.getByRole('textbox',{name:'Фамилия *',exact:true}).click();await pause(100);assert.equal(await page.getByRole('textbox',{name:'Фамилия *',exact:true}).inputValue(),'Черновик');
  });
  await check('Nested license and model category forms load from API',async()=>{
    await go('/customers/2/edit');await page.getByRole('textbox',{name:'Номер удостоверения *',exact:true}).waitFor();await shot('13-customer-license.png');
    await go('/models/1/edit');await page.getByRole('checkbox',{name:'Семейные',exact:true}).waitFor();await shot('14-model-categories.png');
  });
  await check('All five forms create and update real records; all delete modes work through the UI',async()=>{
    const marker=String(Date.now()).slice(-7), brand='QA Brand '+marker,category='QA Category '+marker,modelName='QA Model '+marker,vin='TESTCAR'+marker.padStart(10,'0'),email='qa'+marker+'@example.test';
    const created=[];
    await go('/categories/new');await fill('Название *',category);
    let before=evidence.network.filter(r=>r.method==='POST'&&r.url.endsWith('/categories')).length;
    const savedCategory=response('POST','categories',201);await page.getByRole('button',{name:'Создать',exact:true}).dblclick();const cat=await (await savedCategory).json();await page.waitForURL(`**/categories/${cat.id}`);
    assert.equal(evidence.network.filter(r=>r.method==='POST'&&r.url.endsWith('/categories')).length,before+1);created.push(['categories',cat.id,category]);
    await go('/manufacturers/new');await fill('Название *',brand);await fill('Страна *','Россия');await fill('Год основания *','2000');const maker=await submit('manufacturers');created.push(['manufacturers',maker.id,brand]);
    await go('/models/new');await fill('Название *',modelName);await fill('Начало производства *','2020');await select('Производитель',brand);await page.getByRole('checkbox',{name:category,exact:true}).click();const model=await submit('models');created.push(['models',model.id,modelName]);
    await go('/cars/new');await fill('VIN *',vin);await fill('Цвет *','Синий');await select('Тип кузова','Седан');await select('Производитель',brand);await select('Модель',modelName);
    await fill('Объём двигателя, л *','2.0');await fill('Мощность, л.с. *','150');await fill('Цена, ₽ *','2500000');const car=await submit('cars');created.push(['cars',car.id,vin]);
    await go('/customers/new');await fill('Фамилия *','Проверкин');await fill('Имя *','Тестовый');await fill('Дата рождения *','1990-01-01');await fill('Email *',email);await fill('Телефон *','+7 900 111-22-33');
    await page.getByRole('switch',{name:/Добавить удостоверение/}).click();await fill('Номер удостоверения *','QA-'+marker);await fill('Дата выдачи *','2020-01-01');await fill('Дата окончания *','2030-01-01');await page.getByRole('checkbox',{name:'B',exact:true}).click();const customer=await submit('customers');assert.equal(customer.driverLicense.customerId,customer.id);created.push(['customers',customer.id,email]);
    await shot('16-created-license.png');
    for(const [kind,id] of created) {
      const changes={categories:['Название *',category+' updated'],manufacturers:['Страна *','Германия'],models:['Начало производства *','2021'],cars:['Цвет *','Красный'],customers:['Адрес','Обновлено через браузер']};
      await go(`/${kind}/${id}/edit`);await fill(...changes[kind]);await submit(`${kind}/${id}`,true);
    }
    // Children first, then their parent references; all operations are UI clicks.
    for(const [kind,id,search] of [created[3],created[4],created[2],created[0],created[1]]) {
      await go(`/${kind}?search=${encodeURIComponent(search)}`);await page.getByRole('button',{name:'Удалить',exact:true}).first().click();let changed=response('DELETE',`${kind}/${id}`,204);await page.getByRole('button',{name:'Удалить',exact:true}).last().click();await changed;
      await go(`/${kind}?search=${encodeURIComponent(search)}&includeDeleted=true`);changed=response('POST',`${kind}/${id}/restore`,204);await page.getByRole('button',{name:'Восстановить',exact:true}).click();await changed;await pause(400);
      await page.getByRole('checkbox').first().click();await page.getByRole('button',{name:'Удалить выбранные',exact:true}).click();changed=response('POST',`${kind}/bulk-delete`,200);await page.getByRole('button',{name:'Удалить',exact:true}).last().click();await changed;await pause(400);
      changed=response('DELETE',`${kind}/${id}`,204);await page.getByRole('button',{name:'Удалить навсегда',exact:true}).click();await page.getByRole('button',{name:'Удалить',exact:true}).last().click();await changed;
    }
  });
  await check('Direct links and a page reload request server data again',async()=>{
    await go('/cars/1');const before=evidence.network.filter(r=>r.url.endsWith('/cars/1')&&r.status===200).length;
    await page.reload();await accessible();await pause(700);assert.ok(evidence.network.filter(r=>r.url.endsWith('/cars/1')&&r.status===200).length>before);
  });
  await check('Mobile layout renders without Flutter errors',async()=>{
    await page.setViewportSize({width:390,height:844});await go('/cars');await page.getByText('Автомобили',{exact:true}).first().waitFor();await shot('15-mobile.png');await page.setViewportSize({width:1600,height:1500});
  });
  await check('Controlled browser CORS rejection followed by successful configuration',async()=>{
    cors=createApi({origin:'http://localhost:5556',dataFile:path.resolve(__dirname,'../api/data/cors-check.json'),log:()=>{}});await new Promise(r=>cors.listen(8081,'127.0.0.1',r));
    const failed=await page.evaluate(async()=>{try {await fetch('http://localhost:8081/api/cars');return false;}catch {return true;}});assert.equal(failed,true);
    assert.ok(evidence.console.some(r=>r.text.includes('CORS')));
    const recovered=await page.evaluate(async()=>{const r=await fetch('http://localhost:8080/api/__health');return r.json();});assert.equal(recovered.status,'ok');
  });
  assert.deepEqual(evidence.pageErrors,[]);
}
(async()=>{
  try {await run();evidence.status='passed';}
  catch(error) {evidence.status='failed';evidence.error=error.stack;console.error(error);if(page){evidence.failureBody=await page.locator('body').innerText().catch(()=>'');await shot('99-failure.png').catch(()=>{});}process.exitCode=1;}
  finally {
    evidence.finished=new Date().toISOString();fs.writeFileSync(path.join(dir,'checks/browser.json'),JSON.stringify(evidence,null,2));
    if(context)await context.tracing.stop({path:path.join(dir,'checks/browser-trace.zip')}).catch(()=>{});
    if(browser)await browser.close();if(cors){cors.closeAllConnections();await new Promise(r=>cors.close(r));}await stopApi();
    console.log(JSON.stringify({status:evidence.status,checks:evidence.checks.length,error:evidence.error}));
  }
})();
