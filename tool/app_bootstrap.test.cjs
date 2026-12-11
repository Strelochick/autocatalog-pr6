'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const code = fs.readFileSync(path.join(__dirname, '../web/app_bootstrap.js'), 'utf8');

async function run({registrations = [], controller = null, flag = false, fail = false, href} = {}) {
  const scripts = [], message = {textContent: ''}, stored = new Map();
  if (flag) stored.set('autocatalog-retired-worker:/autocatalog/', '1');
  let reloads = 0;
  let replacement;
  await vm.runInNewContext(code, {
    URL,
    navigator: {serviceWorker: {controller, getRegistrations: async () => {
      if (fail) throw Error('unavailable');
      return registrations;
    }}},
    document: {baseURI: 'https://example.test/autocatalog/',
      getElementById: () => message, createElement: () => ({}),
      body: {appendChild: value => scripts.push(value)}},
    sessionStorage: {getItem: key => stored.get(key),
      setItem: (key, value) => stored.set(key, value), removeItem: key => stored.delete(key)},
    location: {href,replace: url=>replacement=url,reload: () => reloads++},
  });
  return {scripts, message: message.textContent, reloads, replacement};
}
const worker = {scriptURL: 'https://example.test/autocatalog/flutter_service_worker.js?v=old'};
test('legacy path links redirect once to the canonical root hash URL',async()=>{
 const r=await run({href:'https://example.test/autocatalog/orders/123?status=draft'});
 assert.equal(r.replacement,'https://example.test/autocatalog/#/orders/123?status=draft');
 assert.equal(r.scripts.length,0);
});
test('canonical hash links retain route filters without redirecting',async()=>{
 const r=await run({href:'https://example.test/autocatalog/#/cars?yearFrom=2020'});
 assert.equal(r.replacement,undefined);assert.equal(r.scripts.length,1);
});

test('fresh page loads the current bootstrap in its actual subdirectory', async () => {
  const r = await run();
  assert.equal(r.scripts[0].src, 'https://example.test/autocatalog/flutter_bootstrap.js');
  assert.equal(r.reloads, 0);
});
test('legacy worker is unregistered before one reload, not before stale Dart starts', async () => {
  let unregistered = 0;
  const r = await run({controller: worker, registrations: [{
    scope: 'https://example.test/autocatalog/', active: worker,
    unregister: async () => {unregistered++; return true;},
  }]});
  assert.equal(unregistered, 1); assert.equal(r.reloads, 1);
  assert.equal(r.scripts.length, 0);
});
test('other apps and non-Flutter workers are left alone', async () => {
  let unregistered = 0;
  const registrations = [
    {scope: 'https://example.test/other/', active: worker},
    {scope: 'https://example.test/autocatalog/', active: {scriptURL: 'https://example.test/autocatalog/custom.js'}},
  ].map(r => ({...r, unregister: async () => unregistered++}));
  const r = await run({registrations});
  assert.equal(unregistered, 0); assert.equal(r.scripts.length, 1);
});
test('stuck controller cannot cause an infinite reload loop', async () => {
  const r = await run({controller: worker, flag: true});
  assert.equal(r.reloads, 0); assert.equal(r.scripts.length, 0);
  assert.match(r.message, /Закройте вкладку/);
});
test('failure is visible instead of silently launching a stale application', async () => {
  const r = await run({fail: true});
  assert.match(r.message, /Не удалось/); assert.equal(r.scripts.length, 0);
});
