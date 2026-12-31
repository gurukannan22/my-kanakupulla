# Architecture and privacy boundaries

## Code boundaries

| Layer | Responsibilities |
| --- | --- |
| [Domain](../lib/domain) | Dart models, integer-paise calculations, ledger rules and the ledger repository interface |
| [Application](../lib/application) | Account and record operations, import reconciliation, debt, planning, book lifecycle and service contracts |
| [Data](../lib/data) | SQLite and legacy secure-storage codecs, Supabase RPC and row mapping, Android channels, file formats and platform plugins |
| [Presentation](../lib/ui) | Flutter widgets, navigation, lifecycle observation, user prompts and display state |
| [Bootstrap](../lib/bootstrap/bootstrap.dart) | Creates adapters and injects them into the app for the active identity |

Application and domain code run on the Dart VM. Flutter screens read the
ledger through `LedgerReader` and make changes through `AppController`.
Screens also receive device services and Together operations through application
interfaces. The architecture test checks import boundaries across these layers.

## Shared Flutter state

Riverpod connects the Flutter UI to the open book. A provider scope is keyed
by the book controller so changing books disposes the previous scope and its
subscriptions. The controller stays owned by `BookSession`. A book revision
provider observes controller notifications, including changes that do not need
a save. Screens can watch the full book state or select individual settings.
The Goals list and detail share a read-only goal snapshot.

Provider overrides supply auth, device services and the Together repository.
The auth stream drives identity changes, and `BookSession` still orders opening,
saving and closing books. Widgets call `AppController` to make ledger changes.
Keep form drafts, tab selection and animations local to their widgets.

Each route lives in its own folder under [screens](../lib/ui/screens). Keep
screen-specific widgets in separate Dart files alongside their screen, with
their state or painter in the same file. Private widgets can use a Dart part
to stay in the screen's library. Put reusable widgets and scopes in
[common](../lib/ui/common). The app root, device session, shell and theme live
under [lib/ui](../lib/ui).

`BookSession` sequences opens, writes and closes across identity changes.
`DeviceBookStore` keeps the owner-specific storage keys and handles recovery
from legacy secure storage. `DeviceSession` presents loading, retry and unlock
screens and observes the Flutter lifecycle. The Android activity registers
separate SMS and PDF channels, and the existing SMS parser continues to
classify messages before they cross the channel.

`StartCoordinator` waits for unlock and gives the first Android launch checks
up to two seconds to hand over a request. A requested page takes priority over
the tutorial, permissions and account setup. Each launch check can run
independently on resume. On a new phone, `DeviceBookStore` tries to restore the
cloud copy before showing the book. Account setup still waits for the cloud
check to confirm the book is empty.

Android classifies the install on its first launch with this feature by
comparing its package's first install and last update times. An install updated
before that launch skips the permissions page. The tutorial depends on the
account instead: it shows when the latest sign-in is the one that created the
account and the book is still empty. Android preferences excluded
from backup and device transfer keep each owner's tutorial and permission
versions. The app saves a version when the owner finishes or skips its page.

## Personal records

The Android entry point opens a separate device book for each authenticated
Supabase user ID and a separate offline book. The app switches the entire
navigation tree when identity changes. Example records belong to the
injectable demo controller used by tests. The normal app starts with Cash.

The controller keeps the current ledger and related views in memory. The
existing SQLite device book still stores durable records; this is ordinary
app-private storage, not application-level encryption. Android backup
exclusions and the existing device unlock remain in place. The secure-storage
reader remains for older device books. Startup is usable offline if the
backend does not initialize.

The device book is intentionally retained for upgrades until there is a
verified replacement. An in-memory cache alone cannot preserve a ledger
after app exit or process death. No existing local book or cloud copy is
deleted by this change.

Postings are signed integer paise. Account balances include opening amounts and postings. Transfers and valuation adjustments move balances without adding income or spending. A refund offsets spending in the original category on the refund date. Loan payments apply interest first and post the remaining principal as a transfer. A bill occurrence uses its plan ID and due date to prevent duplicate generation. Monthly recurrence preserves the original day through short months. Automatic posting runs on opening or resuming the app. A goal contribution allocates money to a plan without creating an additional asset.

## Cloud data

Supabase Auth establishes identity for online features. Each signed-in phone
keeps the whole private book in its own SQLite database and shares it with the
owner's other phones through one cloud copy.

**Merging.** `CloudBackup` never replaces a cloud copy it has not taken in.
Each install has a random id and a counter, and every upload carries its mark
(`install:n`) and the marks it already includes. A phone compares the cloud
copy with the last book both sides had (a sync point in SQLite) and
`book_merge.dart` combines them field by field. Records added on either side
are kept, and a removal counts only when the other side left the record as it
was. When both sides changed the same value, this phone's value is used and
the book from before the merge is kept as an earlier copy. Without a shared
sync point nothing is treated as removed. Theme, hidden amounts and app lock stay on each
phone, and payments found on the phone are never uploaded.

**When it runs.** After each save, on opening, unlocking and returning to the
app, on pull to refresh, when another device uploads, and every 15 seconds
while the app is open. After an upload the database sends an empty message on
the owner's private Realtime channel (`book:<owner id>`), and open devices then
check at once. Only the owner can receive it and no client can send it. The
timed check covers missed messages, and is the only one until
`20261224160000_book_change_signal.sql` is applied. A check
reads only the mark and downloads the book when the mark is new. Changes reach
another phone while it is open; a closed app catches up when it opens. A
failed upload is tried again at the next check or opening. A copy that cannot
be read, or that a newer app wrote, is left alone.

**Signing in is required.** Signed out, only the sign-in screen is shown and no
book is open. Signed in, the book opens from the phone without internet. If
Supabase cannot start, `LastOwner` names the last signed-in book, which opens
without its cloud copy until the next normal start. A signed-in book that
cannot be opened asks to try again instead of showing an empty one.

**Records from before.** The old book without an account (`offline`) is only
ever read. `DeviceBookTransfer` offers its records after sign-in and adds them
only when the owner agrees, because the account may belong to someone else or
already hold them. They count as moved once the account's own database has them.

**Backup file.** An optional JSON file with the exact copy, sealed with AES-GCM
when the owner sets a password. Reading one adds its records like a merge
without a shared sync point, after keeping an earlier copy.

**Limits.** The check and the upload are separate requests. If two phones
upload at the same moment, the later copy replaces the earlier one, and the
earlier phone adds its records back at its next check because the mark no
longer includes them. If that phone is not opened again, its last change stays
only on that phone.

**What is uploaded.** `cloud_wire.dart` shapes each upload. Rows are shortened
or repaired to fit the table limits, so one value cannot stop the backup. A
compressed exact copy of the book travels in
`personal_book_meta.savings_planning.exact_copy`, and a restore reads it first.
Lists and details without a column therefore survive on a server that does not
have their SQL. A copy without it is read from the rows, and the phone keeps
what those rows cannot hold.

**Earlier copies.** `DeviceCopies` keeps one copy of the book a day for 30 days
and the newest ten. It also keeps both books before a merge that had to choose
between two values, removed a record, or had no shared sync point. They stay on the phone. Going back to one keeps the current book
first and then syncs like any other edit.

**Signed-in devices.** Each upload lists the sessions that use the book with a
device name, Android and app version, and when it signed in and was last seen.
One is the main phone: the first to sign in, until another is chosen or it signs
out. The app lets only the main phone sign out others, and signing out there
signs out all of them. This is a rule of the app, not of the server, since every
device holds the same account. Signing out another device marks it in that list.
At its next check, which is at once while it is open, that phone sends its unsent
changes and signs itself out, and its records stay on it. Signing out all others also
ends the other sessions at Supabase, so they cannot renew. A single device's
session is not ended on the server.

Activity CSV export creates a readable file for the chosen workspace.

Together uses normalized database rows scoped to the active couple workspace. A person explicitly adds a shared expense or publishes a monthly summary. The summary table stores only period totals. It has no merchant, account or receipt details. Authenticated users can manage their own published summaries. The backend enforces workspace membership through row-level policies. The invitation entry point limits attempts per user. Shared goal increments run atomically. The settlement function serializes concurrent repayments and rechecks the expected net balance.

## Android inputs

The SMS bridge asks for read permission after the person chooses to scan. An optional device preference repeats the check on opening or resuming, using the existing permission. It inspects recent messages locally and passes only candidate IDs, dates, amounts and direction to Flutter. It skips unsupported messages, credentials and recognized failure notifications. Review remains available through manual entry or statements when access is denied. No provider or inbox upload runs in the background.

CSV, XLS, XLSX and PDF statements are read on the phone. PDFBox gives each word of a PDF and its place, and `statement_layout.dart` rebuilds the table. A PDF password is used once and never stored. Pages of a scanned PDF are drawn into the app's cache, read with ML Kit on the phone and deleted. Imported rows retain source information. Exact re-imports skip previously seen rows for that account; ambiguous duplicate charges require review. Matching an existing entry records provenance without adding another posting. OCR uses ML Kit on a user-selected receipt image and presents text for review. Generic scheduled reminders omit personal amounts and descriptions.

