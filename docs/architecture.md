# Architecture and privacy boundaries

## Personal records

The Android entry point opens a separate encrypted device book for each authenticated Supabase user ID and a separate offline book. The app switches the entire navigation tree when identity changes. Example records belong to the injectable demo controller used by tests. The normal app starts with an empty cash account.

The controller applies changes to a balanced ledger, budgets, goals and planner items in memory. DeviceSession queues versioned snapshots through Flutter Secure Storage and displays a retry action on failure. Disk reads and writes are ordered across identity changes. A snapshot contains the personal book, matched import keys, transaction history and planner attachments. Snapshot size grows with attached photos. Restore reads the full candidate before replacing the current book. App lock uses Android device authentication on launch and return from background. The device lock preference stays local during restore.

Postings are signed integer paise. Account balances include opening amounts and postings. Transfers and valuation adjustments move balances without adding income or spending. A refund offsets spending in the original category on the refund date. Loan payments apply interest first and post the remaining principal as a transfer. A bill occurrence uses its plan ID and due date to prevent duplicate generation. Monthly recurrence preserves the original day through short months. Automatic posting runs on opening or resuming the app. A goal contribution allocates money to a plan without creating an additional asset.

## Cloud data

Supabase Auth establishes the user identity. Private cross-device sync is opt-in. The client encrypts the personal book with AES-GCM and derives its key from the user's passphrase using PBKDF2-HMAC-SHA256 and a fresh salt. Sync credentials are retained in the device's secure storage. Only ciphertext, owner ID and revision are stored on the server. A foreground timer and Sync now compare the cloud revision and a digest of the last synchronized contents. The database accepts writes only against the expected revision. Concurrent offline edits surface a choice between copies. Manual encrypted backups use a separate table and can also be saved as files. CSV exports are readable by whoever has the selected file.

Together uses normalized database rows scoped to the active couple workspace. A person explicitly adds a shared expense or publishes a monthly summary. The summary table stores only period totals. It has no merchant, account or receipt details. Authenticated users can manage their own published summaries. The backend enforces workspace membership through row-level policies. The invitation entry point limits attempts per user. Shared goal increments run atomically. The settlement function serializes concurrent repayments and rechecks the expected net balance.

## Android inputs

The SMS bridge asks for read permission after the person chooses to scan. An optional device preference repeats the check on opening or resuming, using the existing permission. It inspects recent messages locally and passes only candidate IDs, dates, amounts and direction to Flutter. It skips unsupported messages, credentials and recognized failure notifications. Review remains available through manual entry or statements when access is denied. No provider or inbox upload runs in the background.

CSV and XLSX are parsed locally. PDFBox extracts text on Android. Imported rows retain source information and a stable key incorporating the destination account and occurrence count. Matching an existing entry records provenance without adding another posting. OCR uses ML Kit on a user-selected receipt image and presents text for review. Generic scheduled reminders omit personal amounts and descriptions.

