import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';
import { MongoClient } from 'mongodb';
import { credential, createLedger, Problem } from './ledger.mjs';

export function connect(env = process.env) {
  if (!env.MONGODB_URI || !/^[a-zA-Z0-9_-]{1,48}$/.test(env.MONGODB_DB ?? '')) {
    throw new Error('Set MONGODB_URI and MONGODB_DB.');
  }
  const client = new MongoClient(env.MONGODB_URI, {
    maxPoolSize: 16, serverSelectionTimeoutMS: 5000, socketTimeoutMS: 12000,
    readConcern: { level: 'majority' },
  });
  return { client, ledger: createLedger(client, env.MONGODB_DB) };
}

async function json(request) {
  const media = request.headers['content-type']?.split(';')[0].trim().toLowerCase();
  if (media !== 'application/json') throw new Problem(415, 'invalid');
  const chunks = [];
  let size = 0;
  for await (const chunk of request) {
    size += chunk.length;
    if (size > 8192) throw new Problem(413, 'invalid');
    chunks.push(chunk);
  }
  try {
    return JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(Buffer.concat(chunks)));
  } catch {
    throw new Problem(400, 'invalid');
  }
}

export function createApi(ledger) {
  return createServer({ headersTimeout: 7000, requestTimeout: 18000 }, async (req, res) => {
    const send = (status, value) => {
      if (!res.destroyed) {
        res.writeHead(status, {
          'Content-Type': 'application/json; charset=utf-8',
          'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff',
        });
        res.end(JSON.stringify(value));
      }
    };
    try {
      if (req.method === 'GET' && req.url === '/health') return send(200, { ok: true });
      if (req.method === 'GET' && req.url === '/ledger') {
        const access = credential(req.headers.authorization);
        return send(200, await ledger.read(access));
      }
      if (req.method === 'POST' && ['/groups', '/entries'].includes(req.url)) {
        const access = credential(req.headers.authorization);
        const body = await json(req);
        const result = req.url === '/groups'
          ? await ledger.create(access, body)
          : await ledger.append(access, req.headers['idempotency-key'], body);
        return send(result.created ? 201 : 200, result.snapshot);
      }
      return send(404, { code: 'missing' });
    } catch (error) {
      if (error instanceof Problem) return send(error.status, { code: error.code });
      console.error('Ledger request failed', {
        type: error?.constructor?.name, code: Number.isInteger(error?.code) ? error.code : undefined,
      });
      return send(503, { code: 'unavailable' });
    }
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const { client, ledger } = connect();
  await ledger.prepare();
  const api = createApi(ledger);
  api.listen(Number(process.env.LEDGER_PORT ?? 8793), process.env.LEDGER_BIND ?? '127.0.0.1',
    () => console.log('Shared Ledger API is listening.'));
  for (const signal of ['SIGTERM', 'SIGINT']) {
    process.once(signal, () => api.close(() => client.close()));
  }
}
