# Kanakupulla backlog

Scope decision: no bank sync, multi-currency or web application. INR is the sole currency. Financial information below remains demo-only until a secure, durable repository is connected and verified.

## Foundation

1. Connect the applied Supabase schema to authenticated users with secure asynchronous repositories; handle loading, failure, sign-out, account isolation and offline behavior. Test row-level security across two users. Do not enable real data until pairing-code rate limits and access rules are verified.
2. Complete ledger invariants, account and transaction editing, categories, dates, refunds, settlements and audit revisions. Ensure all summaries derive from the ledger.
3. Replace demo budgets with persisted monthly budgets, then add periods, categories, alerts and shared-budget permissions. The current session-only budget prototype is not a backend feature.

## Financial tracking and automation

4. Implement consent-based on-device Android SMS parsing, permission-denied alternatives, deduplication and review. Raw messages and OTPs must not be uploaded by default.
5. Add CSV/XLSX/PDF statement import with local processing where feasible, provenance, deterministic matching, proposed corrections and an approval/audit trail. Test redacted statements before claiming support.
6. Add recurring bills, subscriptions and payments, reminders, idempotent occurrence generation and cash-flow projections.
7. Add reports, configurable dashboard widgets, transaction filters, labels, rules, templates, bulk editing and import/export.

## Planning and shared finances

8. Persist goals and contributions, target dates and shared permissions. Connect couples pairing and granular sharing only after security and rate-limit tests; implement partial settlements.
9. Add credit card cycles, due dates and repayments; debt principal and interest; investment and asset tracking with manual valuation and distinct contributions and gains.
10. Add receipt attachments and reviewed OCR, warranties and reminders, and shopping lists.
11. Complete app lock, accessibility, local data protection, backups, restore and deletion, observability and release testing. Never treat example numbers as real account information.
