const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process');
const {chromium}=require('../.report-work/browser/node_modules/playwright');
const root=path.resolve(__dirname,'..'), out=path.join(root,'docs/pr6');
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
const variants=[['before-js',5561],['before-wasm',5562],['after-js',5563],['after-wasm',5564]];
(async()=>{
 const children=variants.map(([v,p])=>cp.spawn(process.execPath,[path.join(__dirname,'serve_web.js'),String(p),`C:/flutter-builds/pr6-${v}`],{stdio:'ignore'}));
 // Use a dedicated fixture copy: never modify the user's API database.
 const apiDir=path.join(root,'.report-work/pr6-api');fs.mkdirSync(apiDir,{recursive:true});
 const server=cp.spawn(process.execPath,[path.join(root,'mock-server.js'),'--port','18086','--origin','http://localhost:5563','--data',path.join(apiDir,'catalog.json'),'--auth-data',path.join(apiDir,'auth.json')],{stdio:'ignore'});
 // The build points to port 8080. Route ONLY API requests to the isolated backend.
 const browser=await chromium.launch({headless:true,executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe'});
 const measurements=[],checks=[],errors=[];
 try {
 await sleep(1200);
 if(!process.argv.includes('--screens-only')) for(const [v,port] of variants){
  for(let trial=0;trial<3;trial++){
   const c=await browser.newContext({serviceWorkers:'block',viewport:{width:1280,height:960}});
   const page=await c.newPage(); const cdp=await c.newCDPSession(page);await cdp.send('Network.enable');await cdp.send('Network.setCacheDisabled',{cacheDisabled:true});
   let transferred=0;const files=[];page.on('response',r=>files.push(r.url()));cdp.on('Network.loadingFinished',r=>transferred+=r.encodedDataLength);
   await page.addInitScript(()=>window.addEventListener('flutter-first-frame',()=>{window.pr6FirstFrame=performance.now()}));
   await page.goto(`http://localhost:${port}/login`);await page.waitForFunction(()=>window.pr6FirstFrame>0,{},{timeout:45000});
   await sleep(150); measurements.push({variant:v,trial:trial+1,firstFrameMs:await page.evaluate(()=>window.pr6FirstFrame),transferredBytes:transferred,files});await c.close();
  }
 }
 // Verify the toolkit fallback by disabling WebAssembly before boot.
 const fc=await browser.newContext({serviceWorkers:'block'}), fp=await fc.newPage(), fallback=[];
 fp.on('response',r=>fallback.push(r.url()));await fp.addInitScript(()=>{WebAssembly.validate=()=>false;window.addEventListener('flutter-first-frame',()=>window.ready=true)});
 await fp.goto('http://localhost:5564/login');await fp.waitForFunction(()=>window.ready,{},{timeout:45000});checks.push({check:'Wasm unavailable: JavaScript fallback',pass:fallback.some(u=>u.endsWith('/main.dart.js'))});await fc.close();
 if(process.argv.includes('--measure-only')) return;
 const c=await browser.newContext({serviceWorkers:'block',viewport:{width:1280,height:1000},deviceScaleFactor:1});
 await c.route('http://localhost:8080/api/**',async route=>{try{const response=await route.fetch({url:route.request().url().replace(':8080',':18086')});await route.fulfill({response});}catch{await route.abort('failed')}});
 const session=await (await fetch('http://localhost:18086/api/auth/login',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:'admin@example.test',password:'Admin123!'})})).json();
 let expectedNetworkFailure=false;const expectedErrors=[];
 const page=await c.newPage();page.on('dialog',d=>d.accept()); page.on('pageerror',e=>errors.push(String(e)));page.on('console',m=>{if(m.type()==='error')(expectedNetworkFailure?expectedErrors:errors).push(m.text())});
 await page.goto('http://localhost:5563/login');await sleep(1200);
 await page.evaluate(s=>{for(const [k,v] of Object.entries({auth_access_token:s.accessToken,auth_refresh_token:s.refreshToken,auth_user_cache:JSON.stringify(s.user),auth_session_expires_at:s.sessionExpiresAt,auth_last_activity_at:new Date().toISOString()}))localStorage.setItem('flutter.'+k,JSON.stringify(v))},session);
 const routes=process.argv.includes('--edit-only')?['/cars/1/edit','/manufacturers/1/edit','/models/1/edit','/categories/1/edit','/customers/1/edit']:['/','/cars','/manufacturers','/models','/categories','/customers','/cars/1','/manufacturers/1','/models/1','/categories/1','/customers/1','/cars/new','/manufacturers/new','/models/new','/categories/new','/customers/new','/cars/1/edit','/admin/users','/missing','/forbidden'];
 for(const width of (process.argv.includes('--extras-only')?[]:[360,768,1280,1920])){
  await page.setViewportSize({width,height:1000});
  for(const route of routes){
   await page.keyboard.press('Shift');
   await page.goto('http://localhost:5563'+route);await page.waitForLoadState('networkidle');await sleep(1000);
   if(page.url().includes('/login'))throw Error('Unexpected login redirect; session fixture is invalid');
   const filename=(route==='/'?'home':route.slice(1).replaceAll('/','-'))+'-admin-'+width+'.png';
   await page.screenshot({path:path.join(out,'screenshots',filename)});
   checks.push({check:`release route ${route} at ${width}`,url:page.url(),pass:await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)});
  }
 }
 if(process.argv.includes('--edit-only'))return;
 await page.setViewportSize({width:1280,height:1000});
 // Check query retention after reload at a real internal URL.
 await page.goto('http://localhost:5563/cars?search=BMW&sort=price,desc');await sleep(800);await page.reload();await sleep(800);
 checks.push({check:'internal URL reload retains query',pass:page.url().includes('search=BMW')&&page.url().includes('sort=price,desc')});
 // Toggle outage at browser transport, then retry in the same page.
 expectedNetworkFailure=true;let offline=true;await page.route('**/api/**',async route=>offline?route.abort('failed'):route.fallback());
 await page.goto('http://localhost:5563/cars');await sleep(4500);await page.screenshot({path:path.join(out,'screenshots/api-unavailable-1280.png')});
 await page.locator('flt-semantics-placeholder').evaluateAll(xs=>xs.forEach(x=>x.click()));await sleep(300);
 let retry=page.getByRole('button',{name:'Повторить',exact:true});
 checks.push({check:'API outage offers retry',pass:await retry.count()>0});
 offline=false;if(await retry.count()){await retry.last().click();await sleep(1700)}
 await page.mouse.wheel(0,-3000);await sleep(200);await page.screenshot({path:path.join(out,'screenshots/api-recovered-1280.png')});checks.push({check:'API recovers without reload',pass:await retry.count()===0});expectedNetworkFailure=false;

 // Live resize of a real form; keyboard validation and dropdown interaction.
 await page.goto('http://localhost:5563/manufacturers/new');await sleep(800);
 await page.locator('flt-semantics-placeholder').evaluateAll(xs=>xs.forEach(x=>x.click()));await sleep(300);
 const textboxes=page.getByRole('textbox');
 if(await textboxes.count()) {
   await textboxes.first().fill('Проверка изменения ширины');
   await page.setViewportSize({width:360,height:500});await sleep(400);
   checks.push({check:'live resize retains input with reduced height',pass:await textboxes.first().inputValue()==='Проверка изменения ширины'});
   await page.screenshot({path:path.join(out,'screenshots/form-resize-keyboard-height-360.png')});
 }

 if(await textboxes.count()) {
   // Unsaved-data prompt through a real form navigation action.
   await page.getByRole('button',{name:'В каталог',exact:true}).click();await sleep(400);
   await page.screenshot({path:path.join(out,'screenshots/unsaved-dialog-360.png')});
   const stay=page.getByRole('button',{name:'Продолжить редактирование',exact:true});
   checks.push({check:'unsaved changes dialog survives narrow viewport',pass:await stay.count()>0});
   if(await stay.count())await stay.click();
 }
 for(const w of [360,1280]){
   await page.setViewportSize({width:w,height:900});
   await page.evaluate(()=>localStorage.setItem('flutter.auth_last_activity_at',JSON.stringify(new Date(Date.now()-151000).toISOString())));
   await page.reload();await sleep(1600);await page.screenshot({path:path.join(out,'screenshots',`session-warning-${w}.png`)});await page.keyboard.press('Tab');
 }
 // Real sessions for the two other role-specific screens.
 for(const [email,password,route,role] of [['client@example.test','Client123!','/cabinet','customer'],['manager@example.test','Manager123!','/manager','manager']]) {
   const ss=await (await fetch('http://localhost:18086/api/auth/login',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password})})).json();
   await page.evaluate(s=>{for(const [k,v] of Object.entries({auth_access_token:s.accessToken,auth_refresh_token:s.refreshToken,auth_user_cache:JSON.stringify(s.user),auth_session_expires_at:s.sessionExpiresAt,auth_last_activity_at:new Date().toISOString()}))localStorage.setItem('flutter.'+k,JSON.stringify(v))},ss);
   for(const width of [360,768,1280,1920]){await page.setViewportSize({width,height:900});await page.goto('http://localhost:5563'+route);await sleep(800);await page.screenshot({path:path.join(out,'screenshots',role+'-'+width+'.png')});checks.push({check:`${role} route at ${width}`,pass:page.url().endsWith(route)});}
 }
 // Public auth screens and actual HTML startup (bootstrap deliberately delayed).
 const pub=await browser.newContext({viewport:{width:360,height:800},serviceWorkers:'block'});const pp=await pub.newPage();
 await pp.route('**/flutter_bootstrap.js',async r=>{await sleep(2500);await r.continue()});
 await pp.goto('http://localhost:5563/login',{waitUntil:'commit'});await sleep(300);await pp.screenshot({path:path.join(out,'screenshots/html-startup-360.png')});await pp.waitForFunction(()=>!document.getElementById('startup'),{},{timeout:45000});await pp.unroute('**/flutter_bootstrap.js');
 for(const w of [360,768,1280,1920]){await pp.setViewportSize({width:w,height:900});for(const r of ['/login','/register']){await pp.goto('http://localhost:5563'+r);await sleep(1000);await pp.screenshot({path:path.join(out,'screenshots',r.slice(1)+'-'+w+'.png')});}}

 await pub.route('http://localhost:8080/api/**',async route=>{const response=await route.fetch({url:route.request().url().replace(':8080',':18086')});await route.fulfill({response});});
 await pp.goto('http://localhost:5563/login');await sleep(900);await pp.locator('flt-semantics-placeholder').evaluateAll(xs=>xs.forEach(x=>x.click()));await sleep(200);
 await pp.getByRole('textbox').first().focus();await pp.keyboard.type('client@example.test');await pp.keyboard.press('Tab');await pp.keyboard.type('Client123!');
 await pp.getByRole('button',{name:'Войти',exact:true}).focus();await pp.keyboard.press('Enter');await sleep(1200);
 checks.push({check:'keyboard login with Tab and Enter',pass:!pp.url().includes('/login')});
 await pub.close();
 // Keyboard navigation through standard semantics and buttons, including rail.
 for(const w of [360,768,1280,1920]){await page.setViewportSize({width:w,height:900});await page.goto('http://localhost:5563/cars');await sleep(800);await page.locator('flt-semantics-placeholder').evaluateAll(xs=>xs.forEach(x=>x.click()));for(let i=0;i<8;i++)await page.keyboard.press('Tab');const focus=await page.evaluate(()=>({tag:document.activeElement?.tagName,role:document.activeElement?.getAttribute('role')}));await page.keyboard.press('Shift+Tab');checks.push({check:`keyboard focus at ${w}`,focus,pass:focus.tag!=='BODY'});}
 await c.close();
 } finally {
 fs.writeFileSync(path.join(out,process.argv.includes('--edit-only')?'measurements/browser-edit.json':process.argv.includes('--extras-only')?'measurements/browser-extras.json':process.argv.includes('--screens-only')?'measurements/browser-screens.json':'measurements/browser.json'),JSON.stringify({browser:browser.version(),network:'local loopback, no throttling',cache:'fresh context per sample, service workers blocked, CDP cache disabled',endpoint:'flutter-first-frame',measurements,checks,errors},null,2));
 await browser.close();for(const p of [...children,server])p.kill();
 }
})().catch(e=>{console.error(e);process.exitCode=1});
