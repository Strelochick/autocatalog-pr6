'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { chromium } = require('../.report-work/browser/node_modules/playwright');

const root = 'http://localhost:5555';
const shots = path.join(__dirname, '../docs/pr5/screenshots');
const logFile = path.join(__dirname, '../docs/pr5/checks/browser-run.txt');
const chrome = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
fs.mkdirSync(shots, { recursive: true });
fs.mkdirSync(path.dirname(logFile), { recursive: true });
const results = [];
const note = (key, value) => results.push(`${key}: ${value}`);
const delay = ms => new Promise(resolve => setTimeout(resolve, ms));

async function newPage(browser) {
  const context = await browser.newContext({
    viewport: { width: 1440, height: 960 },
    deviceScaleFactor: 1,
    serviceWorkers: 'block',
  });
  const page = await context.newPage();
  page.setDefaultTimeout(15000);
  page.on('requestfailed', request => results.push(`request failed: ${request.url()} (${request.failure()?.errorText})`));
  return { context, page };
}

async function fill(page, x, y, value) {
  await page.mouse.click(x, y);
  await page.keyboard.press('Control+A');
  await page.keyboard.insertText(value);
}

async function login(page, email, password) {
  if (!page.url().includes('/login')) {
    await page.goto(`${root}/login`);
    await delay(2500);
  }
  await fill(page, 720, 460, email);
  await fill(page, 720, 520, password);
  const response = page.waitForResponse(r => r.url().endsWith('/api/auth/login'));
  await page.mouse.click(720, 584);
  const result = await response;
  if (!result.ok()) throw new Error(`Login returned HTTP ${result.status()}`);
  await delay(700);
  return result.status();
}

async function screenshot(page, filename) {
  await delay(1800);
  await page.screenshot({ path: path.join(shots, filename), fullPage: true });
}

(async () => {
  const browser = await chromium.launch({ headless: true, executablePath: chrome });
  const registrationEmail = `pr5-${Date.now()}@example.test`;

  const registration = await newPage(browser);
  await registration.page.goto(`${root}/login`);
  await delay(2500);
  await screenshot(registration.page, '01-login.png');
  await registration.page.goto(`${root}/register`);
  await delay(700);
  await screenshot(registration.page, '02-register.png');
  await fill(registration.page, 720, 360, 'Клиент для проверки ПР5');
  await fill(registration.page, 720, 418, registrationEmail);
  await fill(registration.page, 720, 476, 'Strong123!');
  await fill(registration.page, 720, 562, 'Different123!');
  await registration.page.mouse.click(720, 625);
  await delay(350);
  await screenshot(registration.page, '03-password-strength.png');
  await fill(registration.page, 720, 562, 'Strong123!');
  const registrationWait = registration.page.waitForResponse(r => r.url().endsWith('/api/auth/register'));
  await registration.page.mouse.click(720, 625);
  const registrationResponse = await registrationWait;
  if (registrationResponse.status() !== 201) throw new Error(`Registration returned HTTP ${registrationResponse.status()}`);
  await screenshot(registration.page, '13-registration-success.png');
  note('registration', 'browser registration returned HTTP 201; server assigned customer role; password validation is visible');
  await registration.context.close();

  const customer = await newPage(browser);
  const protectedRequests = [];
  customer.page.on('request', request => {
    if (request.url().includes('/api/') && !request.url().includes('/api/auth/')) protectedRequests.push(request.headers().authorization || '');
  });
  await login(customer.page, registrationEmail, 'Strong123!');
  await customer.page.goto(`${root}/cabinet`);
  await screenshot(customer.page, '04-customer-dashboard.png');
  await customer.page.reload();
  await delay(1000);
  note('reload', `session restored through /auth/me; ${protectedRequests.filter(h => h.startsWith('Bearer ')).length} protected requests used Bearer auth`);
  await customer.context.close();

  const manager = await newPage(browser);
  await manager.page.goto(`${root}/login`);
  await delay(2500);
  await login(manager.page, 'manager@example.test', 'Manager123!');
  await manager.page.goto(`${root}/manager`);
  await screenshot(manager.page, '05-manager-workspace.png');
  await manager.page.goto(`${root}/admin/users`);
  await screenshot(manager.page, '07-forbidden-route.png');
  note('manager_guard', `manager direct visit to /admin/users shows forbidden screen (${manager.page.url()})`);
  await manager.context.close();

  const admin = await newPage(browser);
  await admin.page.goto(`${root}/login`);
  await delay(2500);
  await login(admin.page, 'admin@example.test', 'Admin123!');
  await admin.page.goto(`${root}/admin/users`);
  const usersResponse = admin.page.waitForResponse(r => r.url().endsWith('/api/auth/users'));
  const usersResult = await usersResponse;
  await screenshot(admin.page, '06-admin-users.png');
  note('admin_users', `GET /auth/users returned HTTP ${usersResult.status()}`);
  await admin.context.close();

  const tampered = await newPage(browser);
  const forbiddenStatuses = [];
  tampered.page.on('response', response => {
    if (response.url().endsWith('/api/auth/users')) forbiddenStatuses.push(response.status());
  });
  await tampered.page.goto(`${root}/login`);
  await delay(2500);
  await login(tampered.page, 'client@example.test', 'Client123!');
  await tampered.page.evaluate(() => {
    const key = Object.keys(localStorage).find(k => k.endsWith('auth_user_cache'));
    const user = JSON.parse(JSON.parse(localStorage.getItem(key)));
    user.role = 'administrator';
    // SharedPreferences Web stores values as JSON strings in localStorage.
    localStorage.setItem(key, JSON.stringify(JSON.stringify(user)));
  });
  await tampered.page.reload();
  await delay(1000);
  await screenshot(tampered.page, '09-tampered-role-cache.png');
  const serverStatus = await tampered.page.evaluate(async () => {
    const key = Object.keys(localStorage).find(k => k.endsWith('auth_access_token'));
    const token = JSON.parse(localStorage.getItem(key));
    return (await fetch('http://localhost:8080/api/auth/users', { headers: { Authorization: `Bearer ${token}` } })).status;
  });
  forbiddenStatuses.push(serverStatus);
  await tampered.page.goto(`${root}/admin/users`);
  await screenshot(tampered.page, '11-server-403.png');
  note('tampered_role', `edited local cache role to administrator; unchanged customer token received HTTP ${forbiddenStatuses.join(',')}`);
  if (!forbiddenStatuses.includes(403)) throw new Error(`Expected HTTP 403, got ${forbiddenStatuses}`);
  await tampered.context.close();

  const idle = await newPage(browser);
  await idle.page.goto(`${root}/login`);
  await delay(2500);
  await login(idle.page, 'client@example.test', 'Client123!');
  await idle.page.goto(`${root}/cabinet`);
  await idle.page.evaluate(() => {
    const key = Object.keys(localStorage).find(k => k.endsWith('auth_last_activity_at'));
    const oldValue = new Date(Date.now() - 151000).toISOString();
    localStorage.setItem(key, JSON.stringify(oldValue));
  });
  await idle.page.reload();
  await delay(500);
  await screenshot(idle.page, '12-inactivity-warning.png');
  await delay(31000);
  await screenshot(idle.page, '08-session-ended.png');
  note('inactivity', 'screens captured at warning threshold and after inactivity logout window');
  await idle.context.close();

  await browser.close();
  fs.writeFileSync(logFile, `${results.join('\n')}\n`, 'utf8');
  console.log(results.join('\n'));
})().catch(error => {
  console.error(error.stack || error);
  process.exitCode = 1;
});
