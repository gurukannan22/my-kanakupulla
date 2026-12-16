/// Listed investments use the existing investment ledger account and retain
/// their product and optional identifiers alongside other account details.
enum InvestmentProduct {
  mutualFund('Mutual fund', 'Scheme name', 'Folio number'),
  elss('ELSS tax-saving fund', 'Scheme name', 'Folio number'),
  stock('Shares', 'Company name', 'Trading symbol'),
  etf('Exchange-traded fund', 'Fund name', 'Trading symbol'),
  bond('Bonds and debentures', 'Issuer', 'ISIN'),
  government('Government securities', 'Security name', 'ISIN'),
  reit('Real estate investment trust (REIT)', 'Trust name', 'Trading symbol'),
  invit(
    'Infrastructure investment trust (InvIT)',
    'Trust name',
    'Trading symbol',
  ),
  ppf(
    'Public Provident Fund (PPF)',
    'Bank or post office',
    'Account reference',
  ),
  epf('Employees’ Provident Fund (EPF)', 'Employer', 'Member reference'),
  nps('National Pension System (NPS)', 'Pension fund manager', 'Tier'),
  sukanya(
    'Sukanya Samriddhi Account',
    'Bank or post office',
    'Account reference',
  ),
  nsc(
    'National Savings Certificate (NSC)',
    'Post office',
    'Certificate reference',
  ),
  kvp('Kisan Vikas Patra (KVP)', 'Post office', 'Certificate reference'),
  scss(
    'Senior Citizens Savings Scheme',
    'Bank or post office',
    'Account reference',
  ),
  mis('Post Office Monthly Income Scheme', 'Post office', 'Account reference');

  const InvestmentProduct(
    this.label,
    this.descriptionLabel,
    this.referenceLabel,
  );
  final String label, descriptionLabel, referenceLabel;

  static InvestmentProduct? fromKey(String? key) =>
      values.where((product) => product.name == key).firstOrNull;
}
