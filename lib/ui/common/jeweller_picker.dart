import 'package:flutter/material.dart';

import '../../domain/gold_plan_jewellers.dart';
import '../theme.dart';
import 'bank_logo.dart';
import 'control_animation.dart';
import 'picker_bottom_bar.dart';

const _allRegions = 'All';
const _regions = [_allRegions, 'Tamil Nadu', 'South India', 'Pan-India'];

bool _matchesRegion(GoldPlanJeweller jeweller, String region) =>
    switch (region) {
      'Tamil Nadu' => jeweller.region.contains('Tamil Nadu'),
      'South India' =>
        jeweller.region.contains('South India') ||
            jeweller.region.contains('Tamil Nadu'),
      'Pan-India' => jeweller.region.contains('Pan-India'),
      _ => true,
    };

Future<String?> showJewellerPicker(BuildContext context) =>
    showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: sheetStyleOf(context),
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => const _JewellerPicker(),
    );

class _JewellerPicker extends StatefulWidget {
  const _JewellerPicker();
  @override
  State<_JewellerPicker> createState() => _JewellerPickerState();
}

class _JewellerPickerState extends State<_JewellerPicker> {
  String query = '';
  String _region = _allRegions;

  @override
  Widget build(BuildContext context) {
    final matches = goldPlanJewellers
        .where((j) => _matchesRegion(j, _region) && j.matches(query))
        .toList();
    return PickerSheetScaffold(
      heightFactor: 0.85,
      body: ListView.builder(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: K.s3),
        itemCount: matches.length + 1,
        itemBuilder: (context, index) {
          if (index == matches.length) {
            return ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Other jeweller'),
              subtitle: query.trim().isEmpty
                  ? null
                  : Text('Use “${query.trim()}”'),
              onTap: () => Navigator.pop(context, query.trim()),
            );
          }
          final j = matches[index];
          return ListTile(
            leading: BankLogo(j.name),
            title: Text(j.name),
            subtitle: Text([j.region, ...j.plans].join(' · ')),
            onTap: () => Navigator.pop(context, j.name),
          );
        },
      ),
      bottomDock: PickerBottomDock(
        chips: PickerCategoryChips(
          key: const ValueKey('jeweller-regions'),
          sections: _regions,
          selected: _region,
          onSelected: (value) => setState(() => _region = value),
        ),
        searchField: PickerSearchField(
          key: const ValueKey('jeweller-picker-search'),
          maxLength: 120,
          labelText: 'Search jewellers or schemes',
          onChanged: (value) => setState(() => query = value),
        ),
      ),
    );
  }
}
