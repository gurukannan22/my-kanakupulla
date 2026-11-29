# Release checks and remaining coverage

Android and INR are the supported platform and currency. Bank synchronization, multi-currency and a web app are outside scope.

## Verification before distribution

- Exercise Google sign-in, invitation expiry, partner joining and leaving, contributions, partial settlements and revocation on two separately authenticated Android devices against the migrated target project.
- Verify encrypted sync through airplane mode, a stale revision, a wrong passphrase, sign-out during a request and account switching. Confirm that neither account can read the other's snapshot. Test file and cloud restore with a realistic receipt collection.
- Exercise SMS permission grant, denial and revocation with synthetic alerts and representative redacted formats. Verify notification delivery after reboot, timezone changes and background restrictions on supported Android versions.
- Test app lock through Android credential changes, activity recreation and backgrounding. Test TalkBack focus order, large font settings and the receipt picker on physical devices.
- Test each intended bank statement layout with redacted samples. Current support covers the documented date, description and signed-amount format. Broader bank-specific column mapping, scanned statement OCR and password prompts need separate coverage.
- Configure production Android signing and Google OAuth fingerprints for distribution, and verify store eligibility for the SMS permission. The debug artifact is suitable for development testing.

## Product limits in this build

- Cross-device sync resolves divergent books by choosing a copy. The app does not merge concurrent line-level edits. Encrypted cloud snapshots are capped at 16 MB. Back up both copies before resolving a conflict if both contain changes you want to keep.
- Personal and shared planning are separate. Shared budgets show household monthly spending. Custom budget periods and category budgets live in the personal book.
- Card statements, loan terms and investment values use manual inputs. Repayment records, periodic expenses and valuations update the ledger through explicit actions or an enabled automatic bill. Brokerage pricing and interest accrual schedules are outside the implemented calculations.
- Reminders are scheduled per dated item. Android controls delivery time. Choose the next reminder when a recurring occurrence advances.
- Operational feedback is local. The build does not send private transaction data to an analytics or crash-reporting service.

