#!/usr/bin/env node
import { createCipheriv, createDecipheriv, createHash, createHmac, pbkdf2Sync, randomBytes } from 'node:crypto';
import { lstat, readFile, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { createInterface } from 'node:readline';

const versions = new Set(['2025-11-25', '2025-06-18', '2025-03-26', '2024-11-05']);
const defaultVersion = '2025-11-25';
const backupFormat = 'kanakupulla-1';
const actionFormat = 'kanakupulla-mcp-action-1';
const rounds = 210_000;
const maxPaise = 99_999_999_999;
const maxBackup = 50_000_000;
const response = (id, result) => ({jsonrpc: '2.0', id, result});
const rpcError = (id, code, message) => ({jsonrpc: '2.0', id, error: {code, message}});
class InputError extends Error {}
const check = (value, message) => { if (!value) throw new InputError(message); };
const object = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const hash = value => createHash('sha256').update(value).digest('hex');
const paise = value => Number.isSafeInteger(value) && value > 0 && value <= maxPaise;
const date = value => typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(value)
  && !value.startsWith('0000') && !Number.isNaN(Date.parse(value))
  && new Date(value).toISOString().slice(0, 10) === value;
const month = value => typeof value === 'string' && /^\d{4}-(0[1-9]|1[0-2])$/.test(value)
  && !value.startsWith('0000');
const label = value => typeof value === 'string' && value.trim().length >= 1
  && value.trim().length <= 100 && !/[\u0000-\u001f\u007f]/.test(value);
const stableText = value => typeof value === 'string' && value.length > 0 && value.length <= 300;
const info = {name: 'kanakupulla', version: '0.1.0'};

function makeKey(pass, salt, iterations) {
  return pbkdf2Sync(pass, salt, iterations, 32, 'sha256');
}
const aad = (salt, iterations) => Buffer.from(`${backupFormat}:${salt}:${iterations}`);
export function openDocument(raw, pass) {
  const j = JSON.parse(raw);
  check(object(j) && j.format === backupFormat &&
    j.kdf === 'pbkdf2-sha256' && Number.isSafeInteger(j.iterations) &&
    j.iterations >= 100_000 && j.iterations <= 500_000 &&
    typeof j.data === 'string' && typeof j.salt === 'string',
  'Unsupported or damaged encrypted file.');
  const salt = Buffer.from(j.salt, 'base64');
  const b = Buffer.from(j.data, 'base64');
  check(salt.length === 16 && b.length > 28, 'Invalid encrypted file.');
  const decipher = createDecipheriv('aes-256-gcm', makeKey(pass, salt, j.iterations), b.subarray(0, 12));
  decipher.setAAD(aad(j.salt, j.iterations));
  decipher.setAuthTag(b.subarray(-16));
  return Buffer.concat([decipher.update(b.subarray(12, -16)), decipher.final()]).toString('utf8');
}
export function sealDocument(text, pass) {
  const salt = randomBytes(16), nonce = randomBytes(12), s = salt.toString('base64');
  const cipher = createCipheriv('aes-256-gcm', makeKey(pass, salt, rounds), nonce);
  cipher.setAAD(aad(s, rounds));
  const data = Buffer.concat([nonce, cipher.update(text, 'utf8'), cipher.final(), cipher.getAuthTag()]);
  return JSON.stringify({format: backupFormat, kdf: 'pbkdf2-sha256', iterations: rounds, salt: s, data: data.toString('base64')});
}

function demoBook() {
  return { version: 1, accounts: [{id: 'demo', name: 'Demo cash', kind: 'asset', opening: 100_000}],
    entries: [{id: 'import-demo-sms-demo', title: 'SMS debit', date: '2026-11-14T19:00:00.000', kind: 'expense', category: 'Dining', status: 'provisional', refund: null, postings: [['demo', -64000], ['expense', 64000]]}],
    goals: [{title: 'Example trip', saved: 50_000, target: 200_000}],
    budgets: [{title: 'Example budget', period: 1, limit: 90_000, category: null}], items: [], debts: [] };
}
function validateBook(b) {
  check(object(b) && b.version === 1 && ['accounts', 'entries', 'goals', 'budgets', 'items', 'debts']
    .every(k => Array.isArray(b[k])), 'Not a supported Kanakupulla personal backup.');
  check(b.accounts.every(a => object(a) && stableText(a.id) && typeof a.name === 'string'
    && Number.isSafeInteger(a.opening)) &&
    b.entries.every(e => object(e) && typeof e.id === 'string' && date(e.date?.slice?.(0,10))
    && ['expense', 'income', 'transfer'].includes(e.kind) && Array.isArray(e.postings)
    && e.postings.every(p => Array.isArray(p) && typeof p[0] === 'string' && Number.isSafeInteger(p[1]))),
  'Personal backup has an unsupported record.');
  return b;
}
function sum(values) {
  return values.reduce((a, b) => {
    const total = a + b;
    check(Number.isSafeInteger(total), 'Total exceeds the supported range.');
    return total;
  }, 0);
}
const amount = t => sum(t.postings.map(p => Math.max(0, p[1])));
const spent = t => t.kind === 'expense' ? (t.refund == null ? amount(t) : -amount(t)) : 0;
const schema = (properties = {}, required = []) => ({type: 'object', properties, required, additionalProperties: false});
const monthType = {type: 'string', pattern: '^\\d{4}-(0[1-9]|1[0-2])$'};
const dateType = {type: 'string', pattern: '^\\d{4}-\\d{2}-\\d{2}$'};
const amountType = {type: 'integer', minimum: 1, maximum: maxPaise};
const refType = {type: 'string', pattern: '^[a-z]_[a-f0-9]{32}$'};
const stringType = {type: 'string', minLength: 1, maxLength: 100};
const limitType = {type: 'integer', minimum: 1, maximum: 50};
const read = (name, description, inputSchema, call) => ({name, description, inputSchema,
  annotations: {readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false}, call});
const draft = (name, description, inputSchema, call) => ({name, description, inputSchema,
  annotations: {readOnlyHint: false, destructiveHint: false, idempotentHint: true, openWorldHint: false}, call});
const requireMonth = x => check(month(x), 'month must use YYYY-MM.');
const limit = x => {
  check(x === undefined || Number.isInteger(x) && x > 0 && x <= 50, 'limit must be 1–50.');
  return x ?? 20;
};
const safeOwnerFile = async (path, maximum) => {
  const st = await lstat(path);
  check(st.isFile() && st.size <= maximum, 'Choose a regular local file within the size limit.');
  if (process.platform !== 'win32') {
    check((st.mode & 0o077) === 0 && st.uid === process.getuid(), 'Backup and passphrase files must be private and owned by you (chmod 600).');
  }
  return readFile(path, 'utf8');
};
function bookTools({book, demo, pass, outbox, includeTitles}) {
  const secret = randomBytes(32);
  const ref = (prefix, id) => `${prefix}_${createHmac('sha256', secret).update(id).digest('hex').slice(0, 32)}`;
  const accountFor = value => book.accounts.find(a => ref('a', a.id) === value);
  const entryFor = value => book.entries.find(t => ref('t', t.id) === value);
  const monthly = m => book.entries.filter(t => t.date.startsWith(m));
  const snapshot = demo ? 'synthetic demo' : 'encrypted backup snapshot, not live';
  const data = values => ({snapshot, currency: 'INR', ...values});
  const short = (v, fallback) => typeof v === 'string' ? v.slice(0, 100) : fallback;
  const tools = [
    read('list_accounts', 'List personal snapshot accounts by opaque reference. No partner accounts or raw source data.', schema(), () =>
      data({accounts: book.accounts.slice(0, 50).map((a, i) => ({account_ref: ref('a', a.id), account: includeTitles ? short(a.name, 'Account') : `Account ${i + 1}`, kind: a.kind,
        balance_paise: sum([a.opening, ...book.entries.flatMap(t => t.postings.filter(p => p[0] === a.id).map(p => p[1]))])})), truncated: book.accounts.length > 50})),
    read('monthly_summary', 'Summarize one calendar month from the personal snapshot. Amounts are integer paise. Transfers are not spending.', schema({month: monthType}, ['month']), a => {
      requireMonth(a.month);
      const e = monthly(a.month), income = sum(e.filter(t => t.kind === 'income').map(amount)), expense = sum(e.map(spent));
      const categories = new Map();
      for (const t of e) if (t.kind === 'expense') {
        const name = short(t.category || 'Other', 'Other');
        categories.set(name, sum([categories.get(name) ?? 0, spent(t)]));
      }
      return data({month: a.month, income_paise: income, expense_paise: expense, net_paise: sum([income, -expense]),
        by_category: [...categories].sort((a, b) => b[1] - a[1]).slice(0, 50).map(([category, paise]) => ({category, paise})), categories_truncated: categories.size > 50});
    }),
    read('list_transactions', 'List recent personal transactions for a month, without titles by default. No raw SMS, statements, receipts, or attachments.', schema({month: monthType, limit: limitType}, ['month']), a => {
      requireMonth(a.month);
      const rows = monthly(a.month).sort((x, y) => y.date.localeCompare(x.date)), n = limit(a.limit);
      return data({month: a.month, transactions: rows.slice(0, n).map(t => ({
        transaction_ref: ref('t', t.id), ...(includeTitles ? {title: short(t.title, 'Transaction')} : {}),
        date: t.date.slice(0, 10), kind: t.kind, category: short(t.category, 'Other'), status: t.status,
        amount_paise: amount(t), refund: t.refund != null,
        account_refs: book.accounts.filter(a => t.postings.some(p => p[0] === a.id)).map(a => ref('a', a.id))
      })), truncated: rows.length > n});
    }),
    read('list_goals', 'List progress for personal savings goals from the snapshot.', schema({limit: limitType}), a => {
      const n=limit(a.limit);
      return data({goals: book.goals.slice(0,n).map((g,i) => ({goal: includeTitles ? short(g.title,'Goal') : `Goal ${i+1}`, saved_paise:g.saved, target_paise:g.target})), truncated:book.goals.length>n});
    }),
    read('list_budgets', 'List personal budget limits and spending for the period containing the requested month.', schema({month: monthType, limit: limitType}, ['month']), a => {
      requireMonth(a.month);
      const n=limit(a.limit), year=a.month.slice(0,4), monthIndex=Number(a.month.slice(5))-1;
      return data({month: a.month, budgets: book.budgets.slice(0,n).map((b,i) => {
        const period = [1,3,12].includes(b.period) ? b.period : 1;
        const used = sum(book.entries.filter(t => t.date.startsWith(year) &&
          Math.floor((Number(t.date.slice(5,7))-1)/period) === Math.floor(monthIndex/period) &&
          (b.category == null || String(t.category).toLowerCase() === String(b.category).toLowerCase())).map(spent));
        return {budget:includeTitles ? short(b.title, 'Budget') : `Budget ${i+1}`, category:b.category, period_months:period, limit_paise:b.limit, spent_paise:Math.max(0,used)};
      }), truncated:book.budgets.length>n});
    }),
  ];
  if (!outbox) return tools;
  async function stage(payload) {
    const id = hash(JSON.stringify(payload));
    const filename = `kanakupulla-action-${id}.backup`;
    const path = join(outbox, filename);
    const body = JSON.stringify({format: actionFormat, id, ...payload});
    try {
      await writeFile(path, sealDocument(body, pass), {mode: 0o600, flag: 'wx'});
    } catch (e) {
      if (e?.code !== 'EEXIST') throw e;
      check(openDocument(await safeOwnerFile(path, 64000), pass) === body, 'Existing proposal could not be reused.');
    }
    return {status:'proposed, not applied', file:filename, action_id:id,
      next:'Transfer the encrypted file to Android and use Review AI change. Nothing has changed in the ledger.'};
  }
  tools.push(
    draft('propose_transaction', 'Create an encrypted proposal for one private income or expense. Nothing is applied until the owner approves on Android.', schema({
      account_ref:refType, kind:{type:'string', enum:['expense','income']}, date:dateType,
      amount_paise:amountType, title:stringType, category:stringType, request_ref:stringType
    }, ['account_ref','kind','date','amount_paise','title']), async a => {
      const account = accountFor(a.account_ref);
      check(account && ['asset','liability'].includes(account.kind), 'Select a valid personal account from list_accounts.');
      check(date(a.date) && ['expense','income'].includes(a.kind) && paise(a.amount_paise) &&
        label(a.title) && (a.category === undefined || label(a.category)) &&
        (a.request_ref === undefined || label(a.request_ref)), 'Invalid transaction details.');
      return stage({type:'add', accountId:account.id, accountName:account.name, kind:a.kind,
        date:a.date, amountPaise:a.amount_paise, title:a.title.trim(), category:a.category?.trim() ?? 'Other', requestRef:a.request_ref?.trim() ?? ''});
    }),
    draft('propose_expense_correction', 'Propose a new amount for one existing private SMS expense. The owner must check the statement and approve on Android.', schema({
      transaction_ref:refType, amount_paise:amountType
    }, ['transaction_ref','amount_paise']), async a => {
      const t=entryFor(a.transaction_ref), account=t && book.accounts.find(b => b.id===t.postings[0]?.[0]);
      check(t && account && ['asset','liability'].includes(account.kind) && t.id.startsWith(`import-${account.id}-sms-`) &&
        t.kind==='expense' && t.refund == null && t.postings.length===2 && t.postings[0][1]<0 &&
        t.postings[1][0]==='expense' && t.postings[0][1]===-t.postings[1][1] &&
        !book.entries.some(r => r.refund===t.id) && !Object.values(book.matched ?? {}).includes(t.id),
      'Select an unlinked private SMS expense without refunds.');
      check(paise(a.amount_paise) && a.amount_paise!==amount(t),'Provide a different positive amount in paise.');
      return stage({type:'correct', accountId:account.id, accountName:account.name, transactionId:t.id,
        date:t.date.slice(0,10), expectedPaise:amount(t), amountPaise:a.amount_paise});
    }),
  );
  return tools;
}

function parseArgs(args) {
  const map = new Map();
  for (let i=0;i<args.length;i++) {
    const k=args[i];
    check(['--demo','--backup','--passphrase-file','--outbox','--include-titles'].includes(k) && !map.has(k),'Invalid or repeated server option.');
    if (k==='--demo' || k==='--include-titles') map.set(k,true);
    else {
      const value=args[++i];
      check(typeof value==='string' && !value.startsWith('--'), 'Missing local file path.');
      map.set(k,value);
    }
  }
  check(map.has('--demo') !== map.has('--backup'), 'Use --demo or --backup, not both.');
  check(map.has('--backup') === map.has('--passphrase-file') && (!map.has('--demo') || !map.has('--outbox')), 'Real backups require a passphrase file. Demo mode cannot write proposals.');
  return map;
}
function rpc(tools, demo) {
  let protocol, ready=false;
  return async req => {
    if (!object(req) || req.jsonrpc!=='2.0' || typeof req.method!=='string') return rpcError(null,-32600,'Invalid Request');
    if (!Object.hasOwn(req,'id')) {
      if (req.method==='notifications/initialized' && protocol) ready=true;
      return null;
    }
    const {id, method, params} = req;
    if (typeof id!=='string' && !Number.isSafeInteger(id)) return rpcError(null,-32600,'Invalid Request ID');
    if (method==='ping') return response(id,{});
    if (method==='initialize') {
      if (protocol || typeof params?.protocolVersion!=='string') return rpcError(id,-32602,'Invalid initialize parameters');
      protocol=versions.has(params.protocolVersion) ? params.protocolVersion : defaultVersion;
      return response(id,{protocolVersion:protocol, capabilities:{tools:{}}, serverInfo:info,
        instructions:demo?'Synthetic demo only.':'Personal backup snapshot only. Tool output may be sent to the AI provider. Proposals are never applied by this server.'});
    }
    if (!ready) return rpcError(id,-32002,'Server not initialized');
    if (method==='tools/list') return response(id,{tools:tools.map(({call,...tool})=>tool)});
    if (method!=='tools/call') return rpcError(id,-32601,'Method not found');
    const t=tools.find(x=>x.name===params?.name), args=params?.arguments===undefined?{}:params.arguments;
    if (!t || !object(args) || !Object.keys(args).every(k=>Object.hasOwn(t.inputSchema.properties,k)) ||
      !t.inputSchema.required.every(k=>Object.hasOwn(args,k))) return rpcError(id,-32602,'Unknown tool or invalid tool arguments');
    try {
      const result=await t.call(args);
      return response(id,{content:[{type:'text',text:JSON.stringify(result)}]});
    } catch (e) {
      return response(id,{isError:true,content:[{type:'text',text:e instanceof InputError ? e.message : 'Could not complete local operation.'}]});
    }
  };
}
async function main() {
  const flags=parseArgs(process.argv.slice(2));
  const demo=flags.has('--demo'), outbox=flags.get('--outbox');
  let pass, book;
  if (demo) book=demoBook();
  else {
    pass=(await safeOwnerFile(flags.get('--passphrase-file'), 4096)).replace(/\r?\n$/, '');
    check(pass.length >= 12, 'Use the passphrase of your encrypted backup.');
    book=validateBook(JSON.parse(openDocument(await safeOwnerFile(flags.get('--backup'),maxBackup),pass)));
    if (outbox) {
      const st=await lstat(outbox);
      check(st.isDirectory() && (process.platform==='win32' || (st.mode & 0o077)===0 && st.uid===process.getuid()),
        'Use a private local proposal directory you own (chmod 700).');
    }
  }
  const handle=rpc(bookTools({book,demo,pass,outbox,includeTitles:flags.has('--include-titles')}),demo);
  const input=createInterface({input:process.stdin,crlfDelay:Infinity,terminal:false});
  for await (const line of input) {
    if (line.length>65_536) { process.stdout.write(JSON.stringify(rpcError(null,-32600,'Request too large'))+'\n'); continue; }
    let req;
    try { req=JSON.parse(line); }
    catch { process.stdout.write(JSON.stringify(rpcError(null,-32700,'Parse error'))+'\n'); continue; }
    const result=await handle(req);
    if (result) process.stdout.write(JSON.stringify(result)+'\n');
  }
}
if (process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) {
  main().catch(e=>{
    process.stderr.write((e instanceof InputError ? e.message : 'Could not open the local encrypted backup or setup files.')+'\n');
    process.exitCode=1;
  });
}
