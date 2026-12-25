import 'money.dart';

/// Where a payment message came from.
enum CaptureSource {
  sms,
  notification,

  /// A bank's payment mail, read from the mail app's notification.
  mail,
}

/// What a money message says happened.
enum CaptureDirection {
  debit,
  credit,
  refund,
  reversal,
  failed,
  pending,
  mandateDebit,
  liteTopup,
}

extension CaptureDirectionRules on CaptureDirection {
  /// Failed and pending messages are kept hidden so a later outcome can link.
  bool get isOutcomeUnknown =>
      this == CaptureDirection.failed || this == CaptureDirection.pending;

  /// Money left one of the owner's accounts for someone else.
  bool get isOutflow =>
      this == CaptureDirection.debit || this == CaptureDirection.mandateDebit;

  /// Money came in, including refunds and reversals.
  bool get isInflow =>
      this == CaptureDirection.credit ||
      this == CaptureDirection.refund ||
      this == CaptureDirection.reversal;
}

/// Fields read from one allow-listed message. The original text is not kept
/// here; callers that need it for the owner's own review store it locally.
class ParsedMoneyMessage {
  const ParsedMoneyMessage({
    required this.source,
    required this.sender,
    required this.direction,
    required this.receivedAt,
    this.amountPaise,
    this.payeeName,
    this.payeeVpa,
    this.bankCode,
    this.accountSuffix,
    this.viaCard = false,
    this.viaUpiLite = false,
    this.upiRef,
    this.balancePaise,
    this.merchantHint,
  });

  final CaptureSource source;

  /// Normalised SMS sender ID (`HDFCBK`) or app package name.
  final String sender;
  final CaptureDirection direction;
  final DateTime receivedAt;

  /// Null when the message looks like money but its amount was unreadable.
  final int? amountPaise;
  final String? payeeName, payeeVpa;

  /// Short bank code such as `HDFC`, from the sender or the text.
  final String? bankCode;

  /// The last 3 or 4 digits of the account or card shown in the message.
  final String? accountSuffix;
  final bool viaCard, viaUpiLite;

  /// The 12-digit UPI reference (RRN), when present.
  final String? upiRef;
  final int? balancePaise;

  /// A category guessed from merchant words in the message.
  final String? merchantHint;

  bool get isUnparsed => amountPaise == null;
}

/// Bank SMS sender IDs (without the operator prefix) and their bank codes.
const bankSmsSenders = <String, String>{
  'HDFCBK': 'HDFC',
  'HDFCBN': 'HDFC',
  'ICICIB': 'ICICI',
  'ICICIT': 'ICICI',
  'SBIUPI': 'SBI',
  'SBIINB': 'SBI',
  'SBIPSG': 'SBI',
  'CBSSBI': 'SBI',
  'ATMSBI': 'SBI',
  'SBICRD': 'SBI',
  'AXISBK': 'AXIS',
  'AXISBNK': 'AXIS',
  'KOTAKB': 'KOTAK',
  'KOTAKBNK': 'KOTAK',
  'INDUSB': 'INDUSIND',
  'INDUSIND': 'INDUSIND',
  'YESBNK': 'YES',
  'IDFCFB': 'IDFC',
  'PNBSMS': 'PNB',
  'BOIIND': 'BOI',
  'CANBNK': 'CANARA',
  'UNIONB': 'UNION',
  'FEDBNK': 'FEDERAL',
  'AUBANK': 'AU',
  'IOBCHN': 'IOB',
  'INDBNK': 'INDIAN',
  'TNGBNK': 'TNGB',
};

/// UPI and bank app packages whose payment notifications may be read.
const paymentAppPackages = <String, String?>{
  'com.google.android.apps.nbu.paisa.user': null, // Google Pay
  'com.phonepe.app': null,
  'net.one97.paytm': null,
  'in.org.npci.upiapp': null, // BHIM
  'com.dreamplug.androidapp': null, // CRED
  'in.amazon.mShop.android.shopping': null, // Amazon Pay
  'com.snapwork.hdfc': 'HDFC',
  'com.hdfcbank.payzapp': 'HDFC',
  'com.csam.icici.bank.imobile': 'ICICI',
  'com.sbi.lotusintouch': 'SBI',
  'com.sbi.upi': 'SBI',
  'com.axis.mobile': 'AXIS',
  'com.msf.kbank.mobile': 'KOTAK',
  'com.indusind.mobile': 'INDUSIND',
};

/// Mail apps whose notifications may be checked for a bank's payment mail.
const mailAppPackages = <String>{
  'com.google.android.gm', // Gmail
  'com.microsoft.office.outlook',
  'com.yahoo.mobile.client.android.mail',
  'com.samsung.android.email.provider',
  'com.zoho.mail',
  'ch.protonmail.android',
};

/// Bank names as they start a mail's sender name, to bank codes. A mail from
/// any other sender is dropped. Longer names come first.
const mailBankSenders = <String, String>{
  'hdfc bank': 'HDFC',
  'icici bank': 'ICICI',
  'state bank of india': 'SBI',
  'sbi': 'SBI',
  'axis bank': 'AXIS',
  'kotak mahindra bank': 'KOTAK',
  'kotak': 'KOTAK',
  'indusind bank': 'INDUSIND',
  'yes bank': 'YES',
  'idfc first bank': 'IDFC',
  'punjab national bank': 'PNB',
  'pnb': 'PNB',
  'bank of india': 'BOI',
  'canara bank': 'CANARA',
  'union bank of india': 'UNION',
  'federal bank': 'FEDERAL',
  'au small finance bank': 'AU',
  'indian overseas bank': 'IOB',
  'indian bank': 'INDIAN',
  'tamil nadu grama bank': 'TNGB',
};

/// Alert addresses of banks that send mail without a sender name, to bank
/// codes. A mail app then shows the address, or the part before the @. Only
/// banks can own a `.bank.in` address.
const mailBankAddresses = <String, String>{
  'credit_cards@icici.bank.in': 'ICICI',
  'bankalerts@kotak.bank.in': 'KOTAK',
  'cbsalerts.sbi@alerts.sbi.bank.in': 'SBI',
  'alerts@hdfcbank.bank.in': 'HDFC',
  'alerts@axis.bank.in': 'AXIS',
};

/// The bank a mail notification's title names, or null. The title must start
/// with the bank name, so "Offers from HDFC Bank" does not match. When more
/// than one bank uses the same short name, such as "alerts", [message] has to
/// name the bank.
String? mailBank(String title, [String message = '']) {
  final name = title.trim().toLowerCase();
  for (final MapEntry(key: bank, value: code) in mailBankSenders.entries) {
    if (name == bank || name.startsWith('$bank ')) return code;
  }
  final banks = {
    for (final MapEntry(key: address, value: code) in mailBankAddresses.entries)
      if (name == address || name == address.split('@').first) code,
  };
  if (banks.length < 2) return banks.firstOrNull;
  final named = _bankInText(message);
  return banks.contains(named) ? named : null;
}

/// Display name for an app package, for the source chip.
String sourceLabel(CaptureSource source, String sender) {
  if (source == CaptureSource.sms) return 'SMS';
  if (source == CaptureSource.mail) return 'Bank mail';
  return switch (sender) {
    'com.google.android.apps.nbu.paisa.user' => 'GPay',
    'com.phonepe.app' => 'PhonePe',
    'net.one97.paytm' => 'Paytm',
    'in.org.npci.upiapp' => 'BHIM',
    'com.dreamplug.androidapp' => 'CRED',
    'in.amazon.mShop.android.shopping' => 'Amazon Pay',
    _ => paymentAppPackages[sender] ?? 'app',
  };
}

/// Strips the operator prefix (`VM-`, `AD-`) and type suffix (`-S`, `-T`).
String normaliseSmsSender(String sender) {
  var id = sender.trim().toUpperCase();
  id = id.replaceFirst(RegExp(r'^[A-Z]{2}-'), '');
  id = id.replaceFirst(RegExp(r'-[A-Z]$'), '');
  return id;
}

/// The allow-listed sender ID or package, or null when it must be dropped.
String? allowedSender(CaptureSource source, String sender) {
  if (source == CaptureSource.notification) {
    final package = sender.trim();
    return paymentAppPackages.containsKey(package) ? package : null;
  }
  if (source == CaptureSource.mail) {
    final package = sender.trim();
    return mailAppPackages.contains(package) ? package : null;
  }
  final id = normaliseSmsSender(sender);
  return bankSmsSenders.containsKey(id) ? id : null;
}

RegExp _re(String pattern) => RegExp(pattern, caseSensitive: false);

final _otp = _re(
  r'\botp\b|one[ -]?time password|verification code|\bpin\b is|do not share',
);
final _collect = _re(
  r'\b(?:has|have|is|are)\s+requested\b|\brequested\s+(?:money|₹|rs|inr)|'
  r'collect request|payment request|requesting\s+(?:₹|rs|inr)',
);
final _mandateSetup = _re(
  r'(?:mandate|autopay|auto[ -]?pay|e-?mandate|standing instruction).{0,60}?'
  r'\b(?:created|registered|set up|setup|activated|approved|modified|revoked|cancelled)\b',
);
final _mandate = _re(
  r'\b(?:mandate|autopay|auto[ -]?pay|e-?mandate|standing instruction|si debit|nach)\b',
);
final _failed = _re(
  r'\b(?:failed|declined|unsuccessful|not successful|could not be (?:processed|completed)|rejected)\b',
);
final _pending = _re(
  r'\b(?:pending|in progress|processing|awaiting|under process)\b',
);
final _reversal = _re(
  r'(?<!will be )(?<!be )\breversed\b|credited back|\breversal of\b',
);
final _refund = _re(r'\brefund(?:ed)?\b');
final _lite = _re(r'\bupi[ -]?lite\b');
final _liteTopup = _re(
  r'\b(?:top[ -]?up|topped up|added|loaded|load money|add money)\b',
);
final _promo = _re(
  r'\b(?:offer|win|claim|apply now|pre-?approved|limited period|t&c|hurry|'
  r'exclusive|coupon|voucher|click here|download|eligible for|upto|up to \d+% off)\b',
);
final _debitVerb = _re(
  r'\b(?:debited|spent|paid(?! you)|sent(?! you)|withdrawn|deducted|transferred|purchase of|payment of|'
  // ICICI card mail, and Kotak standing instruction mail
  r'used for a transaction of|standing instruction has been processed)\b',
);
final _creditVerb = _re(
  r'\b(?:credited|received|deposited|paid you|sent you)\b',
);
final _currencyAmount = _re(
  r'(?:inr|rs\.?|₹)\s*((?:\d{1,3}(?:,\d{2,3})+|\d+)(?:\.\d{1,2})?)(?![\d])',
);
final _bareAmount = _re(
  r'\b(?:debited|credited)\s+(?:by|for|with)\s+((?:\d{1,3}(?:,\d{2,3})+|\d+)(?:\.\d{1,2})?)(?![\d])',
);
final _balanceBefore = _re(
  r'(?:avl\.?\s*bal|avail(?:able)?\.?\s*bal(?:ance)?|\bbal(?:ance)?\b|limit)[^0-9]{0,12}$',
);
final _suffix = _re(
  r'(?:a/c|acct|account|\bac\b|card)(?:\s*(?:number|no\b\.?))?:?\s*(?:ending(?:\s*(?:with|in))?\s*)?'
  r'\d{0,6}(?:[x*•.]+\s*)\d{0,8}?(\d{3,4})(?!\d)|'
  r'(?:a/c|acct|account|card)\s+ending(?:\s*(?:with|in))?\s*(\d{4})(?!\d)|'
  r'[•*]{2,}\s*(\d{4})(?!\d)|'
  r'\bcard\s+(\d{4})(?!\d)',
);

/// Mail wording that describes a payment that has not happened.
final _notYet = _re(
  r'\b(?:will be|scheduled|upcoming|statement|minimum due|total due|due (?:date|on|by)|payment due)\b',
);
// Mail: "from account ending 1234" and "from account 1234"
final _mailSuffix = _re(r'\b(?:account|a/c|card)\s+(?:no\.?\s*)?(\d{4})(?!\d)');
// Mail: "to VPA shop@bank SARAVANA STORES on" and "towards shop@bank (NAME)"
final _vpaName = _re(
  r'#vpa#\s*[(:-]?\s*(?!(?:on|via|from|ref|upi|using|is|for|has|to|and|your|with)\b)'
  r'([a-z][^.;()\n]*?)(?=\s+(?:on|upi|ref|your|is|has)\b|[.;)]|$)',
);

/// Advice at the end of a mail, such as "Never share your OTP". It is not a
/// sign that the mail carries one.
final _advice = _re(r"\b(?:never|do not|don't)\s+share\b[^.]*\.?");
// "Transferred to Mr. Ravi": the dot would end the name.
final _honorific = _re(r'\b(mr|mrs|ms|dr)\.\s*(?=[a-z])');
// The other side of a transfer into a loan, which has its own debit mail.
final _loanCredit = _re(r'\bloan\s+(?:a/c|account)\b.{0,40}\bcredited\b');
final _mailPayees = <RegExp>[
  // ICICI card: "Info: UPI-123456789012-Tea shop. The Available"
  _re(r'\binfo:\s*(?:upi-\d{12}-)?(.+?)(?=\.(?:\s|$)|$)'),
  // Axis card: "Merchant Name: PTM*TEA SHOP Axis Bank Credit Card No."
  _re(
    r'\bmerchant name:\s*(?:[a-z]{2,4}\*)?(.+?)(?=\s+(?:axis bank|date)\b|[.;]|$)',
  ),
  // Kotak: "Beneficiary Name: RAVI K Transaction Date:"
  _re(r'\bbeneficiary\s+name:\s*(.+?)(?=\s+transaction\b|[.;]|$)'),
  _vpaName,
  // HDFC card: "towards TEA SHOP on 14 Oct"
  _re(
    r'\btowards\s+(?!vpa\b)(.+?)(?=\s+(?:on|with|via|from|for)\b|/\d|[.;\n(]|$)',
  ),
];
// HDFC: "Sender: RAVI KUMAR (VPA: ...)"
final _mailPayers = <RegExp>[
  _re(r'\bsender:\s*(.+?)(?=\s*\(|\s+[a-z]\.\s|[.;]|$)'),
  _vpaName,
];
final _cardWord = _re(r'\b(?:credit card|debit card|card)\b');
final _ref = _re(
  r'\b(?:upi|ref(?:erence)?|rrn|utr|txn|transaction)(?:[^0-9]{0,24}?)(\d{12})(?!\d)',
);
final _vpa = _re(r'\b([a-z0-9][a-z0-9._-]{1,}@[a-z][a-z0-9]{1,})\b(?!\.)');
// Axis and IndusInd: "UPI/P2M/434512345684/SARAVANA BHAVAN"
final _upiSlashName = _re(
  r'\b(?:upi|imps)/(?:[a-z0-9]+/)?\d{12}/(.+?)(?=\s+(?:on|not|avl)\b|/|[.;]|\s+-|$)',
);
final _atName = _re(r'\bat\s+(.+?)(?=\s+(?:on|via|ref\w*|avl|txn)\b|[.;\n]|$)');
final _payeePatterns = <RegExp>[
  _upiSlashName,
  // "Paid ₹250 to Saravana Bhavan", "Sent Rs.250 from ... to x@y"
  _re(
    r'\bto\s+(?:vpa\s+)?(.+?)(?=\s+(?:on|ref\w*|upi|via|from|using|at|for|txn|avl|is|was|has|success\w*)\b|[.;\n(]|\s+-|$)',
  ),
  // ICICI: "debited for Rs 250.00 on 05-Dec-26; Saravana Bhavan credited."
  _re(r';\s*(.+?)\s+credited\b'),
  // SBI: "trf to SARAVANA BHAVAN Refno 4321..."
  _re(r'\btrf to\s+(.+?)(?=\s+ref|\.|$)'),
  // Card: "spent on HDFC Bank Card x5678 at AMAZON on 2026-12-05"
  _atName,
];
final _payerPatterns = <RegExp>[
  // GPay: "Ravi Kumar paid you ₹500"
  _re(r'^(.+?)\s+(?:paid|sent) you\b'),
  _upiSlashName,
  _re(
    r'\b(?:from|by)\s+(?:vpa\s+)?(.+?)(?=\s+(?:on|ref\w*|upi|via|to|using|txn|avl|has|is|was|from|in)\b|[.;\n(]|\s+-|$)',
  ),
];
final _notName = _re(
  r'^(?:your|you|a/c|ac|acct|account|bank|card|hdfc bank|icici bank|sbi|x+\d+|\*+\d+|\d+|upi|imps|neft|not you|block|call|transfer|ref\w*)\b',
);

/// Merchant words to category names used elsewhere in the app.
const merchantCategories = <String, String>{
  'swiggy instamart': 'Groceries',
  'swiggyinstamart': 'Groceries',
  'instamart': 'Groceries',
  'swiggy': 'Food delivery',
  'zomato': 'Food delivery',
  'restaurant': 'Dining out',
  'hotel': 'Dining out',
  'bhavan': 'Dining out',
  'cafe': 'Dining out',
  'bakery': 'Dining out',
  'blinkit': 'Groceries',
  'zepto': 'Groceries',
  'bigbasket': 'Groceries',
  'dmart': 'Groceries',
  'grocery': 'Groceries',
  'supermarket': 'Groceries',
  'uber': 'Transport',
  'ola': 'Transport',
  'rapido': 'Transport',
  'irctc': 'Transport',
  'metro': 'Transport',
  'petrol': 'Fuel',
  'fuel': 'Fuel',
  'hpcl': 'Fuel',
  'bpcl': 'Fuel',
  'indianoil': 'Fuel',
  'pharmacy': 'Health',
  'medical': 'Health',
  'apollo': 'Health',
  'hospital': 'Health',
  'netflix': 'Subscriptions',
  'spotify': 'Subscriptions',
  'hotstar': 'Subscriptions',
  'prime video': 'Subscriptions',
  'electricity': 'Electricity',
  'tneb': 'Electricity',
  'airtel': 'Mobile & internet',
  'jio': 'Mobile & internet',
  'broadband': 'Mobile & internet',
  'amazon': 'Shopping',
  'flipkart': 'Shopping',
  'myntra': 'Shopping',
};

/// Category for merchant words in [text], or null.
String? merchantCategory(String text) {
  final lower = text.toLowerCase();
  for (final entry in merchantCategories.entries) {
    if (RegExp('\\b${RegExp.escape(entry.key)}\\b').hasMatch(lower)) {
      return entry.value;
    }
  }
  return null;
}

/// Reads an allow-listed bank SMS or payment app notification.
///
/// Returns null when the sender is not allow-listed, or the message is not a
/// money movement: OTPs, promotions, balance alerts, collect requests and
/// mandate set-up. Failed and pending payments come back with that direction
/// so a later outcome can link to them; they are never prompted.
ParsedMoneyMessage? parseMoneyMessage({
  required CaptureSource source,
  required String sender,
  required String text,
  required DateTime receivedAt,
}) {
  final id = allowedSender(source, sender);
  if (id == null) return null;
  final fromMail = source == CaptureSource.mail;
  // A mail notification is the sender's name, then the subject and preview.
  final titleEnd = fromMail ? text.indexOf('\n') : -1;
  final mailedBy = titleEnd < 0
      ? null
      : mailBank(text.substring(0, titleEnd), text.substring(titleEnd + 1));
  if (fromMail && mailedBy == null) return null;
  var message = text
      .substring(titleEnd + 1)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (fromMail) {
    message = message
        .replaceAll(_advice, '')
        .replaceAllMapped(_honorific, (m) => '${m.group(1)} ');
    if (_notYet.hasMatch(message) || _loanCredit.hasMatch(message)) return null;
  }
  if (message.isEmpty || _otp.hasMatch(message)) return null;
  if (_collect.hasMatch(message) && !_debitVerb.hasMatch(message)) return null;
  if (_mandateSetup.hasMatch(message) &&
      !_re(r'\bdebited\b').hasMatch(message)) {
    return null;
  }

  final debit = _debitVerb.firstMatch(message);
  final credit = _creditVerb.firstMatch(message);
  final lite = _lite.hasMatch(message);
  final hasMoneyWord =
      _currencyAmount.hasMatch(message) || _bareAmount.hasMatch(message);
  if (debit == null &&
      credit == null &&
      !_reversal.hasMatch(message) &&
      !_refund.hasMatch(message)) {
    return null; // balance alerts and other notices
  }
  if (!hasMoneyWord && debit == null && credit == null) return null;

  final suffix =
      _firstGroup(_suffix.firstMatch(message)) ??
      (fromMail ? _firstGroup(_mailSuffix.firstMatch(message)) : null);
  final ref =
      _ref.firstMatch(message)?.group(1) ??
      _re(r'\b(?:upi|imps)/(?:[a-z0-9]+/)?(\d{12})(?!\d)')
          .firstMatch(message)
          ?.group(1);
  if (_promo.hasMatch(message) && suffix == null && ref == null) return null;

  final direction = _direction(message, debit, credit, lite);
  final (amount, balance) = _amounts(message);
  // Mail is noisier than SMS: it must name the amount and the account,
  // payee or reference.
  if (fromMail &&
      (amount == null ||
          (suffix == null && ref == null && !_vpa.hasMatch(message)))) {
    return null;
  }
  final cardSpend = _cardWord.hasMatch(message) && suffix != null;
  final payeeSide = direction.isInflow
      ? _payerPatterns
      : cardSpend
      ? [_atName, ..._payeePatterns]
      : _payeePatterns;
  final vpa = _shownVpa(message);
  // Hide VPAs so a dot inside one does not cut a name short.
  final name = _payee(message.replaceAll(_vpa, _vpaMark), [
    if (fromMail) ...(direction.isInflow ? _mailPayers : _mailPayees),
    ...payeeSide,
  ]);
  final bank = switch (source) {
    CaptureSource.sms => bankSmsSenders[id],
    CaptureSource.mail => mailedBy,
    CaptureSource.notification =>
      paymentAppPackages[id] ?? _bankInText(message),
  };

  return ParsedMoneyMessage(
    source: source,
    sender: id,
    direction: direction,
    receivedAt: receivedAt,
    amountPaise: amount,
    payeeName: name,
    payeeVpa: vpa,
    bankCode: bank,
    accountSuffix: suffix,
    viaCard: cardSpend,
    viaUpiLite: lite,
    upiRef: ref,
    balancePaise: balance,
    merchantHint: merchantCategory('${name ?? ''} ${vpa ?? ''} $message'),
  );
}

/// The UPI ID in [message], or null when the bank hid part of it, as in
/// "*****shop@bank". Half an ID must not pass for a different payee.
String? _shownVpa(String message) {
  final match = _vpa.firstMatch(message);
  if (match == null) return null;
  if (match.start > 0 && '*•'.contains(message[match.start - 1])) return null;
  return match.group(1)!.toLowerCase();
}

String? _firstGroup(RegExpMatch? match) {
  if (match == null) return null;
  for (var i = 1; i <= match.groupCount; i++) {
    if (match.group(i) case final value?) return value;
  }
  return null;
}

CaptureDirection _direction(
  String message,
  RegExpMatch? debit,
  RegExpMatch? credit,
  bool lite,
) {
  if (_reversal.hasMatch(message)) return CaptureDirection.reversal;
  if (_failed.hasMatch(message)) return CaptureDirection.failed;
  if (_refund.hasMatch(message)) return CaptureDirection.refund;
  if (_pending.hasMatch(message)) return CaptureDirection.pending;
  if (lite && _liteTopup.hasMatch(message)) return CaptureDirection.liteTopup;
  final isDebit =
      debit != null && (credit == null || debit.start < credit.start);
  if (isDebit && _mandate.hasMatch(message)) {
    return CaptureDirection.mandateDebit;
  }
  return isDebit ? CaptureDirection.debit : CaptureDirection.credit;
}

/// The transaction amount and, separately, any available balance.
(int?, int?) _amounts(String message) {
  int? amount, balance;
  for (final match in _currencyAmount.allMatches(message)) {
    final paise = parseRupees(match.group(1)!);
    if (paise == null) continue;
    final before = message.substring(
      match.start < 24 ? 0 : match.start - 24,
      match.start,
    );
    if (_balanceBefore.hasMatch(before)) {
      balance ??= paise;
    } else {
      amount ??= paise;
    }
  }
  if (amount == null) {
    final bare = _bareAmount.firstMatch(message);
    if (bare != null) amount = parseRupees(bare.group(1)!);
  }
  return (amount, balance);
}

String? _payee(String message, List<RegExp> patterns) {
  for (final pattern in patterns) {
    for (final match in pattern.allMatches(message)) {
      final cleaned = _cleanName(match.group(1)!);
      if (cleaned != null) return cleaned;
    }
  }
  return null;
}

const _vpaMark = '#vpa#';

String? _cleanName(String raw) {
  if (raw.contains(_vpaMark)) return null;
  var name = raw.trim().replaceAll(
    RegExp(r'''^[\s:'"()-]+|[\s:'",.()-]+$'''),
    '',
  );
  if (name.isEmpty || name.length > 60) return null;
  if (_vpa.hasMatch(name) && _vpa.firstMatch(name)!.group(0) == name) {
    return null; // a bare VPA is kept as the VPA, not the name
  }
  if (_notName.hasMatch(name)) return null;
  if (_currencyAmount.hasMatch(name)) return null;
  if (!RegExp(r'[A-Za-z]').hasMatch(name)) return null;
  return name.replaceAll(RegExp(r'\s+'), ' ');
}

const _bankWords = <String, String>{
  'hdfc': 'HDFC',
  'icici': 'ICICI',
  'sbi': 'SBI',
  'state bank': 'SBI',
  'axis': 'AXIS',
  'kotak': 'KOTAK',
  'indusind': 'INDUSIND',
  'yes bank': 'YES',
  'idfc': 'IDFC',
  'canara': 'CANARA',
  'federal': 'FEDERAL',
};

String? _bankInText(String message) {
  final lower = message.toLowerCase();
  for (final entry in _bankWords.entries) {
    if (RegExp('\\b${entry.key}\\b').hasMatch(lower)) return entry.value;
  }
  return null;
}

/// Bank code for a free-text bank or account name, for account matching.
String? bankCodeForName(String name) => _bankInText(name);
