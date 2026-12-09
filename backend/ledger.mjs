import { createHash } from 'node:crypto';

export class Problem extends Error {
  constructor(status, code) {
    super(code);
    this.status = status;
    this.code = code;
  }
}

export const hash = (value) => createHash('sha256').update(value).digest('hex');
const fingerprint = (value) => hash(JSON.stringify(value));
const invalid = () => new Problem(400, 'invalid');
const missing = () => new Problem(404, 'missing');
const mismatch = () => new Problem(409, 'mismatch');
const MAX_AMOUNT = 100_000_000;
const MAX_ENTRIES = 100_000;
const currencies = new Set(['TRY', 'EUR', 'USD']);
const categories = new Set(['groceries', 'dining', 'travel', 'home', 'other']);
const integer = (value, min, max) => Number.isSafeInteger(value) && value >= min && value <= max;

export function credential(header) {
  if (typeof header !== 'string' || !/^Bearer [a-f0-9]{64}$/.test(header)) {
    throw new Problem(401, 'unauthorized');
  }
  return hash(header.slice(7));
}

function label(value, max) {
  if (typeof value !== 'string') throw invalid();
  const result = value.trim().normalize('NFC');
  if (!result || result.length > max || /[\p{Cc}\p{Cf}]/u.test(result)) throw invalid();
  return result;
}

function member(value, count) {
  if (!integer(value, 0, count - 1)) throw invalid();
  return value;
}

export function validateGroup(body) {
  if (!body || !Array.isArray(body.members) ||
      !integer(body.members.length, 2, 8) || !currencies.has(body.currency)) throw invalid();
  const members = body.members.map((name) => label(name, 32));
  if (new Set(members.map((name) => name.toLowerCase())).size !== members.length) throw invalid();
  return { name: label(body.name, 60), currency: body.currency, members };
}

export function validateEntry(body, count) {
  if (!body || !integer(body.amount, 1, body.kind === 'settlement' ? MAX_AMOUNT * MAX_ENTRIES : MAX_AMOUNT)) throw invalid();
  const amount = body.amount;
  if (body.kind === 'settlement') {
    const from = member(body.from, count);
    const to = member(body.to, count);
    if (from === to) throw invalid();
    return { kind: 'settlement', from, to, amount };
  }
  if (body.kind !== 'expense' || !categories.has(body.category) ||
      !Array.isArray(body.parts) || !integer(body.parts.length, 1, count)) throw invalid();
  const payer = member(body.payer, count);
  let sum = 0;
  const seen = new Set();
  const parts = body.parts.map((part) => {
    if (!part || !integer(part.amount, 1, amount) || seen.has(part.member)) throw invalid();
    const id = member(part.member, count);
    seen.add(id);
    sum += part.amount;
    return { member: id, amount: part.amount };
  }).sort((a, b) => a.member - b.member);
  if (sum !== amount) throw invalid();
  return { kind: 'expense', title: label(body.title, 80), category: body.category, payer, amount, parts };
}

export function nextBalances(balances, entry) {
  const next = [...balances];
  if (entry.kind === 'expense') {
    next[entry.payer] += entry.amount;
    for (const part of entry.parts) next[part.member] -= part.amount;
  } else {
    if (entry.amount > -next[entry.from] || entry.amount > next[entry.to]) {
      throw new Problem(409, 'balanceChanged');
    }
    next[entry.from] += entry.amount;
    next[entry.to] -= entry.amount;
  }
  return next;
}

export function createLedger(client, database) {
  const db = client.db(database);
  const groups = db.collection('groups');
  const entries = db.collection('entries');

  async function prepare() {
    await groups.createIndex({ accessHash: 1 }, { unique: true, name: 'access_hash' });
    await entries.createIndex({ groupId: 1, keyHash: 1 }, { unique: true, name: 'group_intent' });
    await entries.createIndex({ groupId: 1, revision: -1 }, { unique: true, name: 'group_revision' });
  }

  async function read(accessHash) {
    const group = await groups.findOne({ accessHash });
    if (!group) throw missing();
    const recent = await entries.find({ groupId: group._id, revision: { $lte: group.revision } })
      .sort({ revision: -1 }).limit(50).toArray();
    return {
      name: group.name, currency: group.currency, members: group.members,
      revision: group.revision, balances: group.balances,
      total: group.total, expenseCount: group.expenseCount,
      entries: recent.map((entry) => ({ ...entry.body, revision: entry.revision, date: entry.date.toISOString() })),
    };
  }

  async function create(accessHash, body) {
    const group = validateGroup(body);
    const createHash = fingerprint(group);
    let created = true;
    try {
      await groups.insertOne({
        ...group, accessHash, createHash, revision: 0,
        total: 0, expenseCount: 0, balances: group.members.map(() => 0),
      }, { writeConcern: { w: 'majority' } });
    } catch (error) {
      if (error.code !== 11000) throw error;
      const existing = await groups.findOne({ accessHash });
      if (!existing || existing.createHash !== createHash) throw mismatch();
      created = false;
    }
    return { created, snapshot: await read(accessHash) };
  }

  async function append(accessHash, key, raw) {
    if (typeof key !== 'string' || !/^[a-f0-9]{64}$/.test(key)) throw invalid();
    const keyHash = hash(key);
    const date = new Date();
    const created = await client.withSession((session) => session.withTransaction(async () => {
      const group = await groups.findOne({ accessHash }, { session });
      if (!group) throw missing();
      const body = validateEntry(raw, group.members.length);
      const bodyHash = fingerprint(body);
      const prior = await entries.findOne({ groupId: group._id, keyHash }, { session });
      if (prior) {
        if (prior.bodyHash !== bodyHash) throw mismatch();
        return false;
      }
      if (group.revision >= MAX_ENTRIES) throw new Problem(409, 'limit');
      const balances = nextBalances(group.balances, body);
      const expense = body.kind === 'expense';
      const revision = group.revision + 1;
      // Every writer updates the group first, so competing settlements are retried against fresh balances.
      await groups.updateOne({ _id: group._id }, {
        $set: { balances, revision },
        $inc: { total: expense ? body.amount : 0, expenseCount: expense ? 1 : 0 },
      }, { session });
      await entries.insertOne({ groupId: group._id, keyHash, bodyHash, revision, date, body }, { session });
      return true;
    }, { readConcern: { level: 'snapshot' }, writeConcern: { w: 'majority' }, maxCommitTimeMS: 8000 }));
    return { created, snapshot: await read(accessHash) };
  }

  return { prepare, read, create, append };
}
