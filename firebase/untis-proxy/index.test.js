const test = require('node:test');
const assert = require('node:assert');
const { _test: { target, ORIGINS } } = require('./index.js');

test('only WebUntis hosts and paths pass', () => {
  assert.equal(target('/untis/htbla-grieskirchen.webuntis.com/WebUntis/jsonrpc.do?school=x'),
    'https://htbla-grieskirchen.webuntis.com/WebUntis/jsonrpc.do?school=x');
  assert.equal(target('/untis/mobile.webuntis.com/ms/schoolquery2'), 'https://mobile.webuntis.com/ms/schoolquery2');
  assert.equal(target('/neilo.webuntis.com/WebUntis/api/token/new'), 'https://neilo.webuntis.com/WebUntis/api/token/new');
  assert.equal(target('/untis/evil.com/WebUntis/x'), null);
  assert.equal(target('/untis/webuntis.com.evil.com/WebUntis/x'), null);
  assert.equal(target('/untis/a.webuntis.com/admin'), null);
  assert.equal(target('/untis/a.webuntis.com@evil.com/WebUntis/x'), null);
});

test('only the Schulpult origins get CORS', () => {
  assert.ok(ORIGINS.test('https://schulpult.web.app'));
  assert.ok(ORIGINS.test('http://localhost:8090'));
  assert.ok(!ORIGINS.test('https://evil.web.app'));
  assert.ok(!ORIGINS.test('https://schulpult.web.app.evil.com'));
});
