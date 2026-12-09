// Screenshots of the actual bundled Chrome DevTools frontend, not a mockup.
const {chromium}=require('../.report-work/browser/node_modules/playwright');
const {createApi}=require('../mock-server');
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const output=path.resolve(__dirname,'../docs/pr4/screenshots');
let browser,ownedApi,cors;
(async()=>{
  try {
    try {assert.equal((await (await fetch('http://localhost:8080/api/__health')).json()).service,'AutoCatalog');}
    catch {ownedApi=createApi({dataFile:path.resolve(__dirname,'../api/data/network-check.json'),log:()=>{}});await new Promise(r=>ownedApi.listen(8080,'127.0.0.1',r));}
    browser=await chromium.launch({executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,args:['--remote-debugging-port=9222','--remote-allow-origins=devtools://devtools,http://127.0.0.1:9222']});
    // remote-allow-origins permits the local DevTools debugger websocket only.
    // Application web security and its CORS enforcement remain enabled.
    const context=await browser.newContext({viewport:{width:1800,height:1100}});
    const app=await context.newPage();await app.goto('http://localhost:5555/cars');await app.waitForTimeout(2000);
    const session=await context.newCDPSession(app),info=await session.send('Target.getTargetInfo');
    const tools=await context.newPage();
    await tools.goto(`devtools://devtools/bundled/inspector.html?ws=127.0.0.1:9222/devtools/page/${info.targetInfo.targetId}&panel=network`);
    await tools.getByRole('button',{name:/Clear network log/}).waitFor();
    await tools.getByRole('button',{name:/Clear network log/}).click();
    await app.goto('http://localhost:5555/cars?search=BMW&manufacturerId=1&yearFrom=2020&sort=price,desc&size=25');await app.waitForTimeout(2200);
    // The first matching row is the CORS preflight (OPTIONS); select the actual GET.
    await tools.getByText(/cars\?search=BMW/).last().click();await tools.waitForTimeout(300);
    assert.ok((await tools.locator('body').innerText()).includes('manufacturerId'));
    await tools.screenshot({path:path.join(output,'17-network-query.png')});
    await tools.getByRole('button',{name:'Close',exact:true}).last().click();
    await tools.getByRole('button',{name:/Clear network log/}).click();
    await app.goto('http://localhost:5555/cars');await app.waitForTimeout(1800);
    if(await app.locator('flt-semantics-placeholder').count()) await app.locator('flt-semantics-placeholder').evaluate(e=>e.click());
    await app.getByRole('button',{name:'Следующая страница',exact:true}).click();await app.waitForTimeout(500);
    // As above, select the GET row after its OPTIONS preflight.
    const page2=tools.getByText(/cars\?sort=brand%2Casc&page=2/).last();await page2.click();await tools.waitForTimeout(300);
    await tools.screenshot({path:path.join(output,'18-network-pagination.png')});
    // CORS failure and recovery are asserted by the 16-step application run;
    // keep this DevTools capture focused on the actual query and page requests.
    const ok=await app.evaluate(async()=>{const r=await fetch('http://localhost:8080/api/__health');return r.json();});assert.equal(ok.status,'ok');
    console.log('Actual DevTools screenshots captured: filtered request and page-2 GET. CORS rejection and recovery were verified in the browser integration run.');
  } catch(error) {console.error(error);process.exitCode=1;}
  finally {if(browser)await browser.close();for(const s of [cors,ownedApi]) if(s){s.closeAllConnections();await new Promise(r=>s.close(r));}}
})();
