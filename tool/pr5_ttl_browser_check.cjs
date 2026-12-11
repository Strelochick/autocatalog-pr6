'use strict';
const { chromium } = require('../.report-work/browser/node_modules/playwright');
const fs = require('node:fs');
const out = 'docs/pr5/checks/ttl-60-browser.txt';
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
(async () => {
  const browser = await chromium.launch({ headless: true, executablePath: 'C:/Program Files/Google/Chrome/Application/chrome.exe' });
  const context = await browser.newContext({ viewport: { width: 1440, height: 960 }, serviceWorkers: 'block' });
  const page = await context.newPage();
  const trace = [];
  page.on('response', response => {
    const path = new URL(response.url()).pathname;
    if (path.includes('/api/auth/login') || path.includes('/api/auth/refresh') || path.endsWith('/api/cars')) {
      trace.push(`${response.status()} ${path}`);
    }
  });
  await page.goto('http://localhost:5555/login');
  await sleep(2500);
  await page.mouse.click(720, 460); await page.keyboard.insertText('client@example.test');
  await page.mouse.click(720, 520); await page.keyboard.insertText('Client123!');
  await page.mouse.click(720, 584);
  await page.waitForResponse(r => r.url().endsWith('/api/auth/login') && r.status() === 200);
  await sleep(1000);
  const firstRefreshToken = await page.evaluate(() => JSON.parse(localStorage.getItem('flutter.auth_refresh_token')));
  trace.push('wait 61 seconds to cross configured access-token TTL of 60 seconds');
  await sleep(61000);
  // SPA navigation forces an API read without rebuilding AuthNotifier.
  await page.mouse.click(95, 303);
  await sleep(5000);
  const rotated = await page.evaluate(() => JSON.parse(localStorage.getItem('flutter.auth_refresh_token')));
  const carStatuses = trace.filter(line => line.endsWith('/api/cars'));
  const refreshStatuses = trace.filter(line => line.includes('/api/auth/refresh'));
  if (!carStatuses.includes('401 /api/cars') || !carStatuses.includes('200 /api/cars')) throw new Error(`Expected 401 then retried 200 for cars: ${carStatuses}`);
  if (refreshStatuses.filter(line => line.startsWith('200')).length !== 1) throw new Error(`Expected one successful refresh: ${refreshStatuses}`);
  if (rotated === firstRefreshToken) throw new Error('Refresh token was not rotated');
  trace.push('ASSERT: expired request returned 401, one refresh returned 200, original cars request retried with 200, refresh token rotated');

  const refreshFailures = [];
  page.on('response', response => {
    if (new URL(response.url()).pathname.endsWith('/api/auth/refresh')) refreshFailures.push(response.status());
  });
  await page.evaluate(() => {
    localStorage.setItem('flutter.auth_access_token', JSON.stringify('invalid-access-token'));
    localStorage.setItem('flutter.auth_refresh_token', JSON.stringify('invalid-refresh-token'));
  });
  await page.reload();
  await sleep(4000);
  if (refreshFailures.filter(status => status === 401).length !== 1) throw new Error(`Expected one failed refresh and no loop, got ${refreshFailures}`);
  trace.push('ASSERT: invalid refresh was attempted once; session ended without a refresh loop');
  fs.writeFileSync(out, `${trace.join('\n')}\n`, 'utf8');
  console.log(trace.join('\n'));
  await browser.close();
})().catch(error => { console.error(error.stack || error); process.exitCode = 1; });
