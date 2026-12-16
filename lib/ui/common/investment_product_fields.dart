import 'package:flutter/material.dart';

import '../../domain/bank_details.dart';
import '../../domain/investment_product.dart';
import '../theme.dart';

class InvestmentProductDraft {
  InvestmentProductDraft([BankDetails? saved])
    : description = saved?.investmentDescription ?? '',
      reference = saved?.investmentReference ?? '';

  String description, reference;

  BankDetails build(InvestmentProduct product) => BankDetails(
    investmentProduct: product.name,
    investmentDescription: description.trim().isEmpty
        ? null
        : description.trim(),
    investmentReference: reference.trim().isEmpty ? null : reference.trim(),
  );
}

class InvestmentProductFields extends StatelessWidget {
  const InvestmentProductFields({
    super.key,
    required this.product,
    required this.draft,
  });
  final InvestmentProduct product;
  final InvestmentProductDraft draft;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextFormField(
        initialValue: draft.description,
        maxLength: 120,
        decoration: InputDecoration(
          labelText: product.descriptionLabel,
          counterText: '',
        ),
        onChanged: (value) => draft.description = value,
      ),
      const SizedBox(height: K.s3),
      TextFormField(
        initialValue: draft.reference,
        maxLength: 80,
        decoration: InputDecoration(
          labelText: product.referenceLabel,
          counterText: '',
        ),
        onChanged: (value) => draft.reference = value,
      ),
    ],
  );
}
