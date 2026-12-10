import assert from 'node:assert/strict';
import http from 'node:http';
import test from 'node:test';
import { createApp } from '../src/app.js';

function startTestServer() {
  const app = createApp();
  return new Promise((resolve) => {
    const server = http.createServer(app);
    server.listen(0, '127.0.0.1', () => {
      const { port } = server.address();
      resolve({ server, baseUrl: `http://127.0.0.1:${port}` });
    });
  });
}

test('GET /health/dns and GET /api/v1/health/dns return sanitized DNS readiness metadata', async () => {
  const { server, baseUrl } = await startTestServer();
  try {
    for (const path of ['/health/dns', '/api/v1/health/dns']) {
      const res = await fetch(`${baseUrl}${path}`, {
        headers: { 'x-forwarded-proto': 'https', 'x-forwarded-host': 'server.mytsbd.top' },
      });
      assert.equal(res.status, 200);
      assert.equal(res.headers.get('cache-control'), 'no-store');
      const body = await res.json();
      assert.equal(body.success, true);
      assert.equal(body.data.status, 'ok');
      assert.equal(body.data.host, 'server.mytsbd.top');
      assert.equal(body.data.protocol, 'https');
      assert.equal(body.data.tlsTerminated, true);
      assert.deepEqual(body.data.dohRecommended, ['cloudflare', 'google']);
      assert.equal('dbHost' in body.data, false);
    }
  } finally {
    await new Promise((r) => server.close(r));
  }
});

test('GET /health never leaks internal database host or schema name', async () => {
  const { server, baseUrl } = await startTestServer();
  try {
    const res = await fetch(`${baseUrl}/health`);
    assert.ok(res.status === 200 || res.status === 503);
    assert.equal(res.headers.get('cache-control'), 'no-store');
    const body = await res.json();
    assert.equal(typeof body.data.database, 'string');
    assert.ok(['connected', 'disconnected'].includes(body.data.database));
    assert.equal('host' in body.data, false);
  } finally {
    await new Promise((r) => server.close(r));
  }
});
