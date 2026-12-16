/// Loans people in India commonly carry. The type is saved as the loan
/// account's `BankDetails.accountType` label, so it syncs with the account
/// and needs no schema change.
enum LoanType {
  home('Home loan', 'Home'),
  car('Car loan', 'Vehicle'),
  twoWheeler('Two-wheeler loan', 'Vehicle'),
  personal('Personal loan', 'Personal'),
  education('Education loan', 'Personal'),
  gold('Gold loan', 'Secured'),
  property('Loan against property', 'Home'),
  homeTopUp('Home loan top-up', 'Home'),
  securities('Loan against shares or funds', 'Secured'),
  deposit('Loan against FD', 'Secured'),
  insurance('Loan against insurance policy', 'Secured'),
  business('Business loan', 'Business'),
  agriculture('Kisan or agri loan', 'Business'),
  consumer('Consumer durable EMI', 'Personal'),
  cardEmi('Credit card loan or EMI', 'Personal'),
  payLater('Pay later', 'Personal'),
  overdraft('Overdraft', 'Business'),
  other('Other loan', 'Other');

  const LoanType(this.label, this.group);
  final String label;

  /// Groups the picker; vehicles and homes sit together.
  final String group;

  static LoanType? fromLabel(String? label) => label == null
      ? null
      : values.where((t) => t.label == label.trim()).firstOrNull;
}
