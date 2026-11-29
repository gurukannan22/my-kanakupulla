# Kanakupulla MCP companion

A local MCP server for the **personal book**. It uses Node.js 22+ and its
built-in modules. There is no hosting bill, paid API, database credential or
Supabase change. Your chosen AI client may have usage limits or its own
subscription; the companion does not make a paid client free.

| What you want | What this version can do |
| --- | --- |
| Check spending, account balances, savings goals or budgets | Read an encrypted personal backup you chose. The backup is a snapshot, not live. |
| Find an expense | Return date, amount, category, status and a temporary reference. Titles are hidden by default. |
| Add income or an expense, or correct a private SMS expense | When proposals are enabled, create an encrypted change file. The owner reviews and approves it in the Android app. |
| Watch live SMS, run statement imports, manage Together, change budgets or goals, or invite a partner | Keep using the app. No raw messages, statement files, receipts, attachments or partner records are exposed. |

## Try it with sample data

Replace the script path. Use the full path to Node if your client cannot find
it. Run only the command for your client, on the computer with the checkout.

```sh
claude mcp add --transport stdio kanakupulla -- node "/absolute/repo/tool/mcp/server.mjs" --demo
codex mcp add kanakupulla -- node "/absolute/repo/tool/mcp/server.mjs" --demo
```

Ask: “Use Kanakupulla to show November 2026 spending in rupees.” The demo
returns ₹640. See [Claude Code’s setup](https://code.claude.com/docs/en/mcp)
and [Codex’s setup](https://developers.openai.com/codex/mcp).
A cloud-only or tablet client that cannot run a local stdio process cannot
use this connection directly.

## Read your own encrypted backup

1. In Android, open your **You** book, then **More → Settings & privacy →
   Data and display → Save encrypted backup**. Choose a unique passphrase
   of at least 12 characters. Move the backup to the computer running your
   client, into a private folder outside the repo or any cloud drive.
2. In that folder, create a plain text passphrase file using a trusted local
   editor. Put the passphrase on one line. Do not put it in a prompt, command,
   synced folder or commit. Restrict the file to your operating-system account.
   On macOS/Linux, run `chmod 600 /path/book.backup /path/passphrase`. On
   Windows, use the file Security tab or a folder with an owner-only ACL.
3. In your client’s setup command, replace `--demo` with
   `--backup "/path/book.backup" --passphrase-file "/path/passphrase"`.
   Remove/re-add the demo entry or use a different server name. Restart
   the server when you replace the backup. Each person uses a separate backup
   and passphrase, and a separate OS account on a shared computer.

The server does not connect to the network or modify your backup. **The AI
client can still send tool results to its provider.** Only use a client you
trust. Dates, categories, and amounts are sensitive even without names. Add
`--include-titles` only if you want the client to see account, transaction,
goal, and budget names. To disconnect, stop/remove the running server; then
remove the passphrase file if you no longer need it.

## Review a proposed change

1. To enable proposals, create a private folder outside the repo and cloud
   drives. On macOS/Linux, use `mkdir -m 700 /path/proposals`. Add
   `--outbox "/path/proposals"` to the real-backup server and restart it.
2. Ask for one change. For example: “Propose adding a ₹42.50 expense to
   Account 1 on 2026-11-15 as Tea.” The result names an encrypted
   `kanakupulla-action-….backup` file, not a completed edit. Use a distinct
   request reference for each item if logging identical purchases.
3. Transfer that file to Android. In the updated app use **You → More →
   Settings & privacy → Data and display → Review AI change**, pick the file,
   enter the backup passphrase, and verify the account, date and amount.
   Choose **Apply change** or **Cancel**. Do not use **Restore encrypted
   backup** for proposals.
4. An approved edit is recorded in your private history. A correction leaves
   the original SMS record in place and sets it to **Needs review** until
   reconciled with a statement. Stale or already-applied proposals are
   rejected. Use a fresh backup to ask the client about updated numbers.

This does not change automatic SMS capture or normal statement
reconciliation. If private sync was already enabled, the app's normal sync
settings still apply to changes you approve.

## Checks

```sh
node --test tool/mcp/server.test.mjs
flutter test
```

Synthetic fixtures use the test passphrase `fixture-password-only`; never
reuse it for a real backup. Node tests drive the stdio protocol and open
a Dart-encrypted fixture. Flutter tests cover a Node-encrypted proposal,
on-screen cancellation/approval, audit history, and duplicate prevention.
Real Android file picking, AI client login, and live sync are separate checks.
