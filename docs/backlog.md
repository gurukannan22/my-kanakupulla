# Release checks and remaining coverage

Android and INR are the supported platform and currency. Bank synchronization, multi-currency and a web app are outside scope.

## Verification before distribution

- Turn [the staged settlement SQL](../supabase/patches/settlement_write_boundary.sql) into a migration with the Supabase CLI. Test it against a disposable database with the regression script before applying it anywhere else.

- Exercise Google sign-in, invitation expiry, partner joining and leaving, contributions, partial settlements and revocation on two separately authenticated Android devices against the migrated target project.
- Verify the app opens offline, and sign-in or ordinary local edits do not start a personal upload. Test account switching and preservation of an existing book across upgrade. Future storage and backup behavior are not part of this release plan.
- Exercise SMS permission grant, denial and revocation with synthetic alerts and representative redacted formats. Verify notification delivery after reboot, timezone changes and background restrictions on supported Android versions.
- Test app lock through Android credential changes, activity recreation and backgrounding. Test TalkBack focus order, large font settings and the receipt picker on physical devices.
- Test each intended bank statement layout with redacted samples. Current support covers the documented date, description and signed-amount format. Broader bank-specific column mapping, scanned statement OCR and password prompts need separate coverage.
- Configure production Android signing and Google OAuth fingerprints for distribution, and verify store eligibility for the SMS permission. The debug artifact is suitable for development testing.

## Product limits in this build

- Personal backup and cross-device sync controls are not exposed. Before moving to an in-memory cache only, verify an authorized durable ledger for both old and new users and an upgrade path that preserves records; decide what offline access should do.
- Personal and shared planning are separate. Shared budgets show household monthly spending. Custom budget periods and category budgets live in the personal book.
- Card statements, loan terms and investment values use manual inputs. Repayment records, periodic expenses and valuations update the ledger through explicit actions or an enabled automatic bill. Brokerage pricing and interest accrual schedules are outside the implemented calculations.
- Reminders are scheduled per dated item. Android controls delivery time. Choose the next reminder when a recurring occurrence advances.
- Operational feedback is local. The build does not send private transaction data to an analytics or crash-reporting service.

