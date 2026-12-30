// Tests for the Pages Function in functions/library/[[path]].js, the proxy
// that adds the library key for the two web apps. Every test runs once per
// site: preview.webuddhist.com (testing library) and
// prod-preview.webuddhist.com (prod library).
//
//   node --test test/web_functions/
//
// fetch is replaced by a fake that records each upstream call, so nothing goes
// over the network.

import { describe, test, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';

import { onRequest } from '../../functions/library/[[path]].js';

const KEY = 'test-library-key';
const TESTING_LIBRARY = 'https://testing.library.webuddhist.com/api';
const PROD_LIBRARY = 'https://library-prod.webuddhist.com';
const SITES = [
  { name: 'testing site', origin: 'https://preview.webuddhist.com', library: TESTING_LIBRARY },
  { name: 'prod site', origin: 'https://prod-preview.webuddhist.com', library: PROD_LIBRARY },
];

let calls;
let replies;
const realFetch = globalThis.fetch;

beforeEach(() => {
  calls = [];
  replies = [];
  globalThis.fetch = async (url, init) => {
    calls.push({ url: String(url), init });
    const next = replies.shift();
    return next ? next() : new Response('{"ok":true}', { status: 200 });
  };
});

afterEach(() => {
  globalThis.fetch = realFetch;
});

function callAt(origin, path, { method = 'GET', headers = {}, env = { LIBRARY_API_KEY: KEY } } = {}) {
  return onRequest({ request: new Request(`${origin}${path}`, { method, headers }), env });
}

function redirect(status, location) {
  return () => new Response(null, { status, headers: { location } });
}

for (const site of SITES) {
  describe(site.name, () => {
    const LIBRARY = site.library;
    const HOST = new URL(LIBRARY).hostname;
    // "/api" on testing, "" on prod.
    const BASE = new URL(LIBRARY).pathname.replace(/\/$/, '');
    const OTHER_LIBRARY = LIBRARY === TESTING_LIBRARY ? PROD_LIBRARY : TESTING_LIBRARY;
    const call = (path, options) => callAt(site.origin, path, options);

    test('forwards a v2 GET with the key and the query string', async () => {
      const res = await call('/library/v2/texts?limit=20&tag=a&tag=b');
      assert.equal(res.status, 200);
      assert.equal(calls.length, 1);
      assert.equal(calls[0].url, `${LIBRARY}/v2/texts?limit=20&tag=a&tag=b`);
      assert.equal(calls[0].init.headers.get('x-api-key'), KEY);
      assert.equal(calls[0].init.redirect, 'manual');
    });

    test('allows HEAD', async () => {
      const res = await call('/library/v2/languages', { method: 'HEAD' });
      assert.equal(res.status, 200);
      assert.equal(calls[0].init.method, 'HEAD');
    });

    test('refuses methods other than GET and HEAD', async () => {
      for (const method of ['POST', 'PUT', 'PATCH', 'DELETE']) {
        const res = await call('/library/v2/texts', { method });
        assert.equal(res.status, 405, method);
      }
      assert.equal(calls.length, 0);
    });

    test('refuses paths outside /v2', async () => {
      for (const path of ['/library', '/library/', '/library/v1/texts', '/library/admin']) {
        const res = await call(path);
        assert.equal(res.status, 404, path);
      }
      assert.equal(calls.length, 0);
    });

    test('refuses segments that hide a slash or a dot segment', async () => {
      for (const path of [
        '/library/v2/..%2F..%2Fv1',
        '/library/v2/a%2fb',
        '/library/v2/a%5Cb',
        '/library/v2/texts/%2e%2e%2f',
        '/library/v2/texts/%zz',
        '/library/v2//texts',
        '/library/v2/texts/',
      ]) {
        const res = await call(path);
        assert.equal(res.status, 404, path);
      }
      assert.equal(calls.length, 0);
    });

    test('re-encodes path segments', async () => {
      await call('/library/v2/texts/abc%20def');
      assert.equal(calls[0].url, `${LIBRARY}/v2/texts/abc%20def`);
    });

    test('answers 500 without calling the library when the key is missing', async () => {
      const res = await call('/library/v2/texts', { env: {} });
      assert.equal(res.status, 500);
      assert.equal(calls.length, 0);
    });

    test("drops the visitor's cookies and own key", async () => {
      await call('/library/v2/texts', {
        headers: { cookie: 'session=1', 'x-api-key': 'visitor-key', accept: 'application/json' },
      });
      const sent = calls[0].init.headers;
      assert.equal(sent.get('cookie'), null);
      assert.equal(sent.get('x-api-key'), KEY);
      assert.equal(sent.get('accept'), 'application/json');
    });

    test('strips Set-Cookie from the response', async () => {
      replies.push(() => new Response('{}', { status: 200, headers: { 'set-cookie': 'a=1', etag: '"x"' } }));
      const res = await call('/library/v2/texts');
      assert.equal(res.headers.get('set-cookie'), null);
      assert.equal(res.headers.get('etag'), '"x"');
    });

    test('follows a redirect that stays inside the library, over https', async () => {
      replies.push(redirect(307, `${LIBRARY.replace('https:', 'http:')}/v2/texts/`));
      const res = await call('/library/v2/texts');
      assert.equal(res.status, 200);
      assert.equal(calls.length, 2);
      assert.equal(calls[1].url, `${LIBRARY}/v2/texts/`);
      assert.equal(calls[1].init.headers.get('x-api-key'), KEY);
    });

    test('follows a relative redirect inside the library\'s /v2', async () => {
      replies.push(redirect(308, `${BASE}/v2/editions/1`));
      const res = await call('/library/v2/editions/old');
      assert.equal(res.status, 200);
      assert.equal(calls[1].url, `${LIBRARY}/v2/editions/1`);
    });

    test('never sends the key to a redirect that leaves the library', async () => {
      for (const location of [
        'https://evil.example.com/steal',
        `https://${HOST}.evil.example${BASE}/v2/x`,
        `https://user:pass@${HOST}${BASE}/v2/x`,
        `https://${HOST}${BASE}/v1/texts`,
        `https://${HOST}/admin`,
        `//evil.example.com${BASE}/v2/x`,
        `ftp://${HOST}${BASE}/v2/x`,
        // The other site's library: each site keeps to its own.
        `${OTHER_LIBRARY}/v2/x`,
      ]) {
        calls = [];
        replies = [redirect(302, location)];
        const res = await call('/library/v2/texts');
        assert.equal(res.status, 502, location);
        assert.equal(calls.length, 1, location);
      }
    });

    test('answers 502 to a redirect with no Location', async () => {
      replies.push(() => new Response(null, { status: 302 }));
      const res = await call('/library/v2/texts');
      assert.equal(res.status, 502);
    });

    test('stops after three redirects', async () => {
      for (let i = 0; i < 5; i++) replies.push(redirect(302, `${BASE}/v2/texts/${i}`));
      const res = await call('/library/v2/texts');
      assert.equal(res.status, 502);
      assert.equal(calls.length, 4);
    });
  });
}

test('serves each site\'s pages.dev names and deploy URLs from its own library', async () => {
  for (const [origin, library] of [
    ['https://webuddhist-preview.pages.dev', TESTING_LIBRARY],
    ['https://3f2a91c4.webuddhist-preview.pages.dev', TESTING_LIBRARY],
    ['https://webuddhist-prod-preview.pages.dev', PROD_LIBRARY],
    ['https://main.webuddhist-prod-preview.pages.dev', PROD_LIBRARY],
  ]) {
    calls = [];
    const res = await callAt(origin, '/library/v2/texts');
    assert.equal(res.status, 200, origin);
    assert.equal(calls[0].url, `${library}/v2/texts`, origin);
  }
});

test('refuses any other host without calling a library', async () => {
  for (const origin of [
    'https://evil.example.com',
    'http://localhost:8788',
    'https://webuddhist.com',
    'https://preview.webuddhist.com.evil.example',
    'https://evil-preview.webuddhist.com',
    'https://notwebuddhist-preview.pages.dev',
    'https://webuddhist-preview.pages.dev.evil.example',
  ]) {
    const res = await callAt(origin, '/library/v2/texts');
    assert.equal(res.status, 404, origin);
  }
  assert.equal(calls.length, 0);
});
