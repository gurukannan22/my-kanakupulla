# Release checks and remaining coverage

Android and INR are the supported platform and currency. Bank synchronization, multi-currency and a web app are outside scope.

## Verification before distribution

- The hosted project has applied the [settlement write boundary migration](../supabase/migrations/20261208184522_settlement_write_boundary.sql). Authenticated clients can call the settlement RPC and direct inserts are disabled. The two-device check remains open.

- Exercise Google sign-in, invitation expiry, partner joining and leaving, contributions, partial settlements and revocation on two separately authenticated Android devices against the migrated target project.
- On a phone that used the app without an account, update, sign in and add the earlier records. Check that they reach a second phone. Verify that a signed-in app opens without internet, sends its changes later, and that account switching keeps the books apart.
- Save a backup file with and without a password, reinstall, and add it back.
- Exercise SMS permission grant, denial and revocation with synthetic alerts and representative redacted formats. Verify notification delivery after reboot, timezone changes and background restrictions on supported Android versions.
- Test app lock through Android credential changes, activity recreation and backgrounding. Test TalkBack focus order, large font settings and the receipt picker on physical devices.
- Test each intended bank statement layout with a redacted sample: HDFC, Kotak, SBI and Tamil Nadu Grama Bank accounts, and ICICI, SBI, HDFC and Axis cards. The layouts are built from published column names and made-up files. Also check a scanned PDF and one with a password on a phone.
- Finish the one-time setup in [Releasing](releasing.md), then check a released APK on a phone: Google sign-in, an update over an older release, and the required-update screen. Verify store eligibility for the SMS permission before any Play Store release.

## Product limits in this build

- The cloud holds one copy of each book and no history. Earlier copies are only on the phone, and payments found on the phone but not saved yet are never uploaded.
- Personal and shared planning are separate. Shared budgets show household monthly spending. Custom budget periods and category budgets live in the personal book.
- Card statements, loan terms and investment values use manual inputs. Repayment records, periodic expenses and valuations update the ledger through explicit actions or an enabled automatic bill. Brokerage pricing and interest accrual schedules are outside the implemented calculations.
- Reminders are scheduled per dated item. Android controls delivery time. Choose the next reminder when a recurring occurrence advances.
- Operational feedback is local. The build does not send private transaction data to an analytics or crash-reporting service.

