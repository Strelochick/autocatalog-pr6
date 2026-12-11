const fs=require('node:fs'),path=require('node:path');
const {createWebServer}=require('./serve_web'),{createApi}=require('../mock-server');
const {chromium}=require('../.report-work/browser/node_modules/playwright');
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
(async()=>{
 const fixture=path.resolve(__dirname,'../.report-work/pr6-subdir-api');fs.mkdirSync(fixture,{recursive:true});
 const api=createApi({dataFile:path.join(fixture,'catalog.json'),authFile:path.join(fixture,'auth.json'),ttlSeconds:2,origin:'http://localhost:5565',log:()=>{}});
 await new Promise(r=>api.listen(0,'127.0.0.1',r));const apiBase=`http://127.0.0.1:${api.address().port}`;
 const web=createWebServer('C:/flutter-builds/pr6-subdir','/autocatalog/');await new Promise(r=>web.listen(5565,'127.0.0.1',r));
 const browser=await chromium.launch({headless:true,executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe'}),checks=[],errors=[];
 try{
 const c=await browser.newContext({viewport:{width:1280,height:960},serviceWorkers:'block'});
 let blockRefresh=false;
 await c.route('http://localhost:8080/api/**',async route=>{if(blockRefresh&&route.request().url().endsWith('/auth/refresh')){await route.abort('failed');return;}const response=await route.fetch({url:route.request().url().replace('http://localhost:8080',apiBase)});await route.fulfill({response});});
 const page=await c.newPage();page.on('pageerror',e=>errors.push(String(e)));await page.goto('http://localhost:5565/autocatalog/cars?search=BMW&sort=price,desc');await sleep(1200);
 checks.push({check:'subdirectory protected deep link keeps from/query',pass:page.url().includes('/autocatalog/login')&&new URL(page.url()).searchParams.get('from')?.includes('search=BMW')});
 const s=await(await fetch(apiBase+'/api/auth/login',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:'admin@example.test',password:'Admin123!'})})).json();
 await page.evaluate(s=>{for(const [k,v] of Object.entries({auth_access_token:s.accessToken,auth_refresh_token:s.refreshToken,auth_user_cache:JSON.stringify(s.user),auth_session_expires_at:s.sessionExpiresAt,auth_last_activity_at:new Date().toISOString()}))localStorage.setItem('flutter.'+k,JSON.stringify(v));},s);
 await page.reload();await sleep(1200);
 checks.push({check:'subdirectory restore after login',pass:page.url().includes('/autocatalog/cars?search=BMW')});
 await page.reload();await sleep(1200);checks.push({check:'subdirectory refresh preserves path/query and resources',pass:page.url().includes('search=BMW')&&await page.locator('flutter-view').count()>0});
 await page.screenshot({path:path.resolve(__dirname,'../docs/pr6/screenshots/subdirectory-direct-link-1280.png')});

 await sleep(2200);blockRefresh=true;await page.reload();await sleep(3500);
 checks.push({check:'release restore survives offline refresh with expired access',pass:!page.url().includes('/login')&&await page.evaluate(()=>!!localStorage.getItem('flutter.auth_refresh_token'))});
 await page.screenshot({path:path.resolve(__dirname,'../docs/pr6/screenshots/refresh-offline-session-retained-1280.png')});
 blockRefresh=false;await page.locator('flt-semantics-placeholder').evaluateAll(xs=>xs.forEach(x=>x.click()));await sleep(200);
 const retry=page.getByRole('button',{name:'Повторить',exact:true});
 if(await retry.count())await retry.last().click();await sleep(1500);
 checks.push({check:'release retry after offline refresh recovers without reload',pass:!page.url().includes('/login')&&await retry.count()===0});
 await page.screenshot({path:path.resolve(__dirname,'../docs/pr6/screenshots/refresh-recovered-1280.png')});
 const options=await fetch(apiBase+'/api/cars',{method:'OPTIONS',headers:{Origin:'http://localhost:5565','Access-Control-Request-Headers':'Authorization, Content-Type','Access-Control-Request-Method':'GET'}});
 checks.push({check:'API preflight CORS Authorization',pass:options.status===204&&options.headers.get('access-control-allow-origin')==='http://localhost:5565'&&/authorization/i.test(options.headers.get('access-control-allow-headers'))});
 }finally{fs.writeFileSync(path.resolve(__dirname,'../docs/pr6/measurements/subdir-browser.json'),JSON.stringify({checks,errors},null,2));await browser.close();await new Promise(r=>web.close(r));await new Promise(r=>api.close(r));}
})().catch(e=>{console.error(e);process.exitCode=1});
