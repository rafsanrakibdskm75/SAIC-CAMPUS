import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import { rootHealthRouter } from '../src/routes/health.routes.js';

test('GET /health/dns returns structured DNS readiness without internal infra leaks', async () => {
  const app = express();
  app.use('/', rootHealthRouter);
  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });

  try {
    const { port } = server.address();
    const res = await fetch(`http://127.0.0.1:${port}/health/dns`, {
      headers: {
        'x-forwarded-proto': 'https',
        'x-forwarded-host': 'server.mytsbd.top',
      },
    });
    assert.equal(res.status, 200);
    assert.equal(res.headers.get('cache-control'), 'no-store');
    const json = await res.json();
    assert.equal(json.success, true);
    assert.equal(json.data.status, 'ok');
    assert.equal(json.data.host, 'server.mytsbd.top');
    assert.equal(json.data.protocol, 'https');
    assert.equal(json.data.tlsTerminated, true);
    assert.deepEqual(json.data.dohRecommended, ['cloudflare', 'google']);
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});

test('GET /health never exposes internal DB host or database name', async () => {
  const app = express();
  app.use('/', rootHealthRouter);
  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });

  try {
    const { port } = server.address();
    const res = await fetch(`http://127.0.0.1:${port}/health`);
    assert.ok(res.status === 200 || res.status === 503);
    assert.equal(res.headers.get('cache-control'), 'no-store');
    const json = await res.json();
    assert.equal(typeof json.data.database, 'string');
    assert.ok(
      json.data.database === 'connected' || json.data.database === 'disconnected',
    );
    assert.equal('host' in json.data, false);
    assert.equal('engine' in json.data, false);
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});
