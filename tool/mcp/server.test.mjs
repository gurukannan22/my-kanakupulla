import assert from 'node:assert/strict';
import {once} from 'node:events';
import {spawn, spawnSync} from 'node:child_process';
import {mkdtemp, readFile, readdir, writeFile, mkdir, copyFile, chmod, rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {createInterface} from 'node:readline';
import {fileURLToPath} from 'node:url';
import test from 'node:test';
import {openDocument} from './server.mjs';

const server = fileURLToPath(new URL('./server.mjs', import.meta.url));
const fixture = fileURLToPath(new URL('./fixtures/android-book.backup', import.meta.url));
const pass = 'fixture-password-only';
function client(t, args) {
  const child = spawn(process.execPath, [server, ...args], {stdio:['pipe','pipe','pipe']});
  const output = createInterface({input:child.stdout})[Symbol.asyncIterator]();
  const closed = once(child, 'close');
  let n = 0;
  t.after(async () => { child.stdin.end(); await closed; });
  const send = req => child.stdin.write(JSON.stringify({jsonrpc:'2.0', ...req})+'\n');
  const rpc = async (method, params) => {
    const id = ++n;
    send({id,method,params});
    const {value,done}=await output.next();
    assert.equal(done,false,'MCP process must return a response');
    const r=JSON.parse(value);
    assert.equal(r.id,id);
    return r;
  };
  const init = async version => {
    const r=await rpc('initialize',{protocolVersion:version,capabilities:{},clientInfo:{name:'test',version:'1'}});
    send({method:'notifications/initialized'});
    return r.result;
  };
  const call = (name, args) => rpc('tools/call',{name,arguments:args});
  const read = async (name,args) => JSON.parse((await call(name,args)).result.content[0].text);
  return {rpc,init,call,read};
}

async function setup(t) {
  const dir=await mkdtemp(join(tmpdir(),'kanakupulla-mcp-test-'));
  t.after(()=>rm(dir,{recursive:true,force:true}));
  const backup=join(dir,'book.backup'), key=join(dir,'passphrase'), outbox=join(dir,'outbox');
  await copyFile(fixture,backup);
  await chmod(backup,0o600);
  await writeFile(key,pass+'\n',{mode:0o600});
  await mkdir(outbox,{mode:0o700});
  return {backup,key,outbox,args:['--backup',backup,'--passphrase-file',key]};
}

test('stdio negotiates versions; demo has no mutation tools', {timeout:10000}, async t => {
  const c=client(t,['--demo']);
  assert.equal((await c.rpc('tools/list')).error.code,-32002);
  assert.equal((await c.init('2024-11-05')).protocolVersion,'2024-11-05');
  const names=(await c.rpc('tools/list')).result.tools.map(x=>x.name);
  assert.deepEqual(names,['list_accounts','monthly_summary','list_transactions','list_goals','list_budgets']);
  assert.equal((await c.read('monthly_summary',{month:'2026-11'})).expense_paise,64000);
  assert.equal((await c.call('monthly_summary',{month:'2026-15'})).result.isError,true);
  assert.equal((await c.call('monthly_summary',{month:'2026-11',workspace:'together'})).error.code,-32602);
});

test('reads a Dart-encrypted book without returning private titles or raw IDs', {timeout:10000}, async t => {
  const {args}=await setup(t);
  const c=client(t,args);
  assert.equal((await c.init('2025-11-25')).protocolVersion,'2025-11-25');
  const [a]= (await c.read('list_accounts')).accounts;
  assert.equal(a.account,'Account 1');
  assert.equal(a.balance_paise,36000);
  const [tx]= (await c.read('list_transactions',{month:'2026-11'})).transactions;
  assert.equal(tx.title,undefined);
  assert.match(tx.transaction_ref,/^t_[a-f0-9]{32}$/);
  assert.deepEqual(tx.account_refs,[a.account_ref]);
  assert.equal(tx.amount_paise,64000);
  assert.equal((await c.call('propose_transaction',{})).error.code,-32602);
});

test('opt-in writes encrypted, idempotent proposals, not edits to the source', {timeout:10000}, async t => {
  const {args,backup,outbox}=await setup(t);
  const before=await readFile(backup,'utf8');
  const c=client(t,[...args,'--outbox',outbox]);
  await c.init('2025-11-25');
  const [tx]=(await c.read('list_transactions',{month:'2026-11'})).transactions;
  const action={transaction_ref:tx.transaction_ref,amount_paise:62000};
  const proposed=await c.read('propose_expense_correction',action);
  assert.equal(proposed.status,'proposed, not applied');
  const encrypted=await readFile(join(outbox,proposed.file),'utf8');
  assert.ok(!encrypted.includes('62000'));
  const payload=JSON.parse(openDocument(encrypted,pass));
  assert.equal(payload.format,'kanakupulla-mcp-action-1');
  assert.equal(payload.transactionId,'import-cash-sms-1');
  assert.equal(payload.expectedPaise,64000);
  assert.equal(payload.amountPaise,62000);
  assert.equal((await c.read('propose_expense_correction',action)).action_id,proposed.action_id);
  assert.equal((await readdir(outbox)).length,1);
  const [account]=(await c.read('list_accounts')).accounts;
  await c.read('propose_transaction',{account_ref:account.account_ref,kind:'expense',date:'2026-11-15',amount_paise:4250,title:'Fixture tea'});
  assert.equal((await readdir(outbox)).length,2);
  assert.equal((await c.call('propose_transaction',{account_ref:account.account_ref,kind:'expense',date:'2026-02-30',amount_paise:4250,title:'Fixture tea'})).result.isError,true);
  assert.equal(await readFile(backup,'utf8'),before);
  assert.equal((await c.read('monthly_summary',{month:'2026-11'})).expense_paise,64000);
});

test('rejects wrong backup credentials without printing them', {timeout:10000}, async t => {
  const {args,key}=await setup(t);
  await writeFile(key,'wrong-synthetic-password');
  const proc=spawnSync(process.execPath,[server,...args],{input:'',encoding:'utf8',timeout:5000});
  assert.equal(proc.status,1);
  assert.equal(proc.stdout,'');
  assert.ok(!proc.stderr.includes('wrong-synthetic-password'));
});
