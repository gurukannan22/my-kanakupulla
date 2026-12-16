/// Optional bank account details kept with a Bank account so the owner can
/// share them (for example, to receive a payment). Not part of the ledger.
class BankDetails {
  const BankDetails({
    this.bankName,
    this.accountType,
    this.holderName,
    this.accountNumber,
    this.ifsc,
    this.branch,
    this.upiId,
    this.customerId,
    this.crn,
    this.investmentProduct,
    this.investmentDescription,
    this.investmentReference,
  });

  final String? bankName;
  final String? accountType;
  final String? holderName;
  final String? accountNumber;
  final String? ifsc;
  final String? branch;
  final String? upiId;
  final String? customerId;
  final String? crn;
  final String? investmentProduct, investmentDescription, investmentReference;

  bool get isEmpty => toJson().isEmpty;

  /// Lines in the order people usually ask for them, with labels.
  List<(String, String)> get lines => [
    if (holderName case final v?) ('Account holder', v),
    if (bankName case final v?) ('Bank', v),
    if (accountType case final v?) ('Account type', v),
    if (accountNumber case final v?) ('Account number', v),
    if (ifsc case final v?) ('IFSC', v),
    if (branch case final v?) ('Branch', v),
    if (upiId case final v?) ('UPI ID', v),
    if (customerId case final v?) ('Customer ID', v),
    if (crn case final v?) ('CRN', v),
  ];

  /// Plain text for pasting into a chat. Customer ID and CRN are login
  /// identifiers, so they are left out unless asked for.
  String shareText({bool includeLogin = false}) => [
    for (final (label, value) in lines)
      if (includeLogin || (label != 'Customer ID' && label != 'CRN'))
        '$label: $value',
  ].join('\n');

  Map<String, Object?> toJson() => {
    if (bankName != null) 'bank': bankName,
    if (accountType != null) 'type': accountType,
    if (holderName != null) 'holder': holderName,
    if (accountNumber != null) 'number': accountNumber,
    if (ifsc != null) 'ifsc': ifsc,
    if (branch != null) 'branch': branch,
    if (upiId != null) 'upi': upiId,
    if (customerId != null) 'customerId': customerId,
    if (investmentProduct != null) 'investmentProduct': investmentProduct,
    if (investmentDescription != null)
      'investmentDescription': investmentDescription,
    if (investmentReference != null) 'investmentReference': investmentReference,
    if (crn != null) 'crn': crn,
  };

  static BankDetails? fromJson(Object? json) {
    if (json is! Map) return null;
    String? text(String key) {
      final value = json[key];
      return value is String && value.trim().isNotEmpty ? value.trim() : null;
    }

    final details = BankDetails(
      bankName: text('bank'),
      accountType: text('type'),
      holderName: text('holder'),
      accountNumber: text('number'),
      ifsc: text('ifsc')?.toUpperCase(),
      branch: text('branch'),
      upiId: text('upi'),
      customerId: text('customerId'),
      investmentProduct: text('investmentProduct'),
      investmentDescription: text('investmentDescription'),
      investmentReference: text('investmentReference'),
      crn: text('crn'),
    );
    return details.isEmpty ? null : details;
  }
}

/// Last four digits with the rest hidden, for showing on screen.
String maskAccountNumber(String number) {
  final digits = number.replaceAll(RegExp(r'\s'), '');
  if (digits.length <= 4) return digits;
  return '•••• ${digits.substring(digits.length - 4)}';
}

/// Indian IFSC: four letters, a zero, then six letters or digits.
final ifscPattern = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');

/// UPI ID: a handle, @, then the provider.
final upiPattern = RegExp(
  r'^[a-zA-Z0-9._-]{2,256}@[a-zA-Z][a-zA-Z0-9.-]{1,63}$',
);

const bankAccountTypes = [
  'Savings',
  'Current',
  'Salary',
  'NRE',
  'NRO',
  'Joint',
];

/// Banks licensed in India, by group. "Other" lets the owner type a name.
const indianBanks = <String, List<String>>{
  'Public sector banks': [
    'State Bank of India',
    'Bank of Baroda',
    'Bank of India',
    'Bank of Maharashtra',
    'Canara Bank',
    'Central Bank of India',
    'Indian Bank',
    'Indian Overseas Bank',
    'Punjab & Sind Bank',
    'Punjab National Bank',
    'UCO Bank',
    'Union Bank of India',
  ],
  'Private sector banks': [
    'Axis Bank',
    'Bandhan Bank',
    'City Union Bank',
    'CSB Bank',
    'DCB Bank',
    'Dhanlaxmi Bank',
    'Federal Bank',
    'HDFC Bank',
    'ICICI Bank',
    'IDBI Bank',
    'IDFC FIRST Bank',
    'IndusInd Bank',
    'Jammu & Kashmir Bank',
    'Karnataka Bank',
    'Karur Vysya Bank',
    'Kotak Mahindra Bank',
    'Nainital Bank',
    'RBL Bank',
    'South Indian Bank',
    'Tamilnad Mercantile Bank',
    'YES Bank',
  ],
  'Small finance banks': [
    'AU Small Finance Bank',
    'Capital Small Finance Bank',
    'Equitas Small Finance Bank',
    'ESAF Small Finance Bank',
    'Jana Small Finance Bank',
    'North East Small Finance Bank',
    'Shivalik Small Finance Bank',
    'Suryoday Small Finance Bank',
    'Ujjivan Small Finance Bank',
    'Unity Small Finance Bank',
    'Utkarsh Small Finance Bank',
  ],
  'Payments banks': [
    'Airtel Payments Bank',
    'Fino Payments Bank',
    'India Post Payments Bank',
    'Jio Payments Bank',
    'NSDL Payments Bank',
    'Paytm Payments Bank',
  ],
  'Foreign banks': [
    'American Express',
    'Citibank',
    'DBS Bank India',
    'Deutsche Bank',
    'HSBC',
    'SBM Bank India',
    'Standard Chartered',
  ],
  'Co-operative and rural banks': [
    'Saraswat Co-operative Bank',
    'Cosmos Co-operative Bank',
    'TJSB Sahakari Bank',
    'Kerala Gramin Bank',
    'Tamil Nadu Grama Bank',
  ],
};
