import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { once } from 'node:events';
import { test } from 'node:test';
import { createLedger, validateEntry, validateGroup } from './ledger.mjs';
import { connect, createApi } from './server.mjs';

const key = () => randomBytes(32).toString('hex');
const group = { name: 'Aegean Weekend', currency: 'TRY', members: ['Deniz', 'Maya'] };
const expense = {
  kind: 'expense', title: 'Şehir vapuru', category: 'travel', payer: 0, amount: 6001,
  parts: [{ member: 0, amount: 3001 }, { member: 1, amount: 3000 }],
};

async function start(t, ledger) {
  const server = createApi(ledger).listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => new Promise((resolve) => server.close(resolve)));
  const origin = `http://127.0.0.1:${server.address().port}`;
  return async (path, token, body, intent = key()) => {
    const headers = { 'Content-Type': 'application/json', 'Idempotency-Key': intent };
    if (token != null) headers.Authorization = `Bearer ${token}`;
    const result = await fetch(origin + path, body === undefined
      ? { headers }
      : { method: 'POST', headers, body: JSON.stringify(body) });
    return { status: result.status, body: await result.json() };
  };
}

test('validates names, membership and exact shares', () => {
  assert.throws(() => validateGroup({ ...group, members: ['Maya', 'maya'] }), { code: 'invalid' });
  assert.throws(() => validateGroup({ ...group, currency: 'GBP' }), { code: 'invalid' });
  assert.throws(() => validateEntry({ ...expense, amount: 6000 }, 2), { code: 'invalid' });
  assert.throws(() => validateEntry({ ...expense, payer: 2 }, 2), { code: 'invalid' });
  assert.throws(() => validateEntry({ ...expense, parts: [expense.parts[0], expense.parts[0]] }, 2), { code: 'invalid' });
  assert.throws(() => validateEntry({ kind: 'settlement', from: 0, to: 0, amount: 1 }, 2), { code: 'invalid' });
  assert.deepEqual(validateEntry({ ...expense, parts: [...expense.parts].reverse() }, 2),
    validateEntry(expense, 2));
});

test('requires a valid credential and bounds JSON before service access', async (t) => {
  const request = await start(t, new Proxy({}, { get: () => assert.fail('Unexpected service access') }));
  assert.equal(await request('/health').then((r) => r.status), 200);
  assert.equal(await request('/ledger').then((r) => r.status), 401);
  assert.equal(await request('/ledger', 'invalid').then((r) => r.status), 401);
  assert.equal(await request('/entries', key(), { text: 'a'.repeat(9000) }).then((r) => r.status), 413);
});

test('MongoDB transactions and group isolation', { skip: process.env.LEDGER_LIVE_TEST !== '1' }, async (t) => {
  const url = new URL(process.env.MONGODB_URI);
  assert.equal(url.hostname, '127.0.0.1');
  const database = `ledger_test_${randomBytes(9).toString('hex')}`;
  const { client } = connect({ MONGODB_URI: url.href, MONGODB_DB: database });
  t.after(async () => {
    try { await client.db(database).dropDatabase(); } finally { await client.close(); }
  });
  const ledger = createLedger(client, database);
  await ledger.prepare();
  const request = await start(t, ledger);

  await t.test('creates and replays a group and isolates other access keys', async () => {
    const access = key();
    const created = await request('/groups', access, group);
    assert.equal(created.status, 201);
    assert.deepEqual(created.body.balances, [0, 0]);
    assert.deepEqual(await request('/groups', access, group), { status: 200, body: created.body });
    assert.equal((await request('/groups', access, { ...group, name: 'Other' })).body.code, 'mismatch');
    assert.equal((await request('/ledger', key())).status, 404);
    assert.equal((await request('/ledger', access)).status, 200);
    const stored = await client.db(database).collection('groups').findOne();
    assert.notEqual(stored.accessHash, access);
    assert.equal(Object.hasOwn(created.body, 'accessHash'), false);
  });

  await t.test('appends and replays an exact expense only once across concurrent requests', async () => {
    const access = key();
    const intent = key();
    await request('/groups', access, group);
    const results = await Promise.all([
      request('/entries', access, expense, intent),
      request('/entries', access, { ...expense, parts: [...expense.parts].reverse() }, intent),
    ]);
    assert.deepEqual(results.map(({ status }) => status).sort(), [200, 201]);
    for (const result of results) {
      assert.deepEqual(result.body.balances, [3000, -3000]);
      assert.equal(result.body.total, 6001);
      assert.equal(result.body.expenseCount, 1);
      assert.equal(result.body.entries[0].title, expense.title);
      assert.equal(result.body.entries[0].parts[0].amount, 3001);
    }
    assert.equal((await request('/entries', access, { ...expense, title: 'Other fare' }, intent)).body.code, 'mismatch');
    const other = key();
    await request('/groups', other, group);
    assert.equal((await request('/entries', other, expense, intent)).status, 201);
  });

  await t.test('one competing repayment succeeds and the stale one leaves no entry', async () => {
    const access = key();
    await request('/groups', access, group);
    await request('/entries', access, expense);
    const transfer = { kind: 'settlement', from: 1, to: 0, amount: 3000 };
    const intents = [key(), key()];
    const results = await Promise.all(intents.map((intent) => request('/entries', access, transfer, intent)));
    assert.deepEqual(results.map(({ status }) => status).sort(), [201, 409]);
    assert.equal(results.find((item) => item.status === 409).body.code, 'balanceChanged');
    const latest = (await request('/ledger', access)).body;
    assert.deepEqual(latest.balances, [0, 0]);
    assert.equal(latest.revision, 2);
    assert.equal(latest.entries.length, 2);
    assert.equal(latest.total, expense.amount);
    const winner = intents[results.findIndex((item) => item.status === 201)];
    assert.deepEqual(await request('/entries', access, transfer, winner), { status: 200, body: latest });
  });
});
