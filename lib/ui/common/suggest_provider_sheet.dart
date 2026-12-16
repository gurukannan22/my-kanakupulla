import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/provider_directory.dart';
import '../../domain/finance_providers.dart';
import '../theme.dart';
import 'app_services.dart';
import 'control_animation.dart';
import 'sheet_select_field.dart';

/// Providers people added for everyone, plus the signed-in person's own
/// pending ones; empty offline or when the list cannot load.
final sharedProvidersProvider = FutureProvider<List<SharedProvider>>((
  ref,
) async {
  final directory = ref.watch(providerDirectoryProvider);
  if (directory == null) return const [];
  try {
    return await directory.load();
  } catch (_) {
    return const [];
  }
}, dependencies: [providerDirectoryProvider]);

/// Offers to add a typed provider to the list everyone sees. Hidden when
/// signed out or offline, so nothing leaves the phone by default.
class SuggestProviderButton extends ConsumerWidget {
  const SuggestProviderButton({
    super.key,
    required this.kind,
    required this.name,
    this.parent,
    this.onSent,
  });

  final ProviderKind kind;
  final String Function() name;
  final String? parent;
  final VoidCallback? onSent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(authChangesProvider);
    final directory = ref.watch(providerDirectoryProvider);
    if (directory == null || !directory.canSuggest) {
      return const SizedBox.shrink();
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const ValueKey('suggest-provider'),
        icon: const Icon(Icons.group_add_outlined, size: 18),
        label: Text('Share this ${kind.noun} with everyone'),
        onPressed: () async {
          final sent = await showSuggestProviderSheet(
            context,
            kind: kind,
            name: name(),
            parent: parent,
          );
          if (sent) onSent?.call();
        },
      ),
    );
  }
}

/// Collects a provider's public details and sends them for review. Returns
/// whether it was sent.
Future<bool> showSuggestProviderSheet(
  BuildContext context, {
  required ProviderKind kind,
  String name = '',
  String? parent,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      sheetAnimationStyle: sheetStyleOf(context),
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) =>
          _SuggestProviderSheet(kind: kind, name: name, parent: parent),
    ) ??
    false;

class _SuggestProviderSheet extends ConsumerStatefulWidget {
  const _SuggestProviderSheet({
    required this.kind,
    required this.name,
    this.parent,
  });

  final ProviderKind kind;
  final String name;
  final String? parent;

  @override
  ConsumerState<_SuggestProviderSheet> createState() =>
      _SuggestProviderSheetState();
}

class _SuggestProviderSheetState extends ConsumerState<_SuggestProviderSheet> {
  late final _name = TextEditingController(text: widget.name.trim());
  late final _parent = TextEditingController(text: widget.parent?.trim());
  final _website = TextEditingController();
  final _logo = TextEditingController();
  String? _category;
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _name.dispose();
    _parent.dispose();
    _website.dispose();
    _logo.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final kind = widget.kind;
    final problem = checkProviderSuggestion(
      kind: kind,
      name: _name.text,
      website: _website.text,
      logoUrl: _logo.text,
      parent: _parent.text,
    );
    if (problem != null) return setState(() => _error = problem);
    final directory = ref.read(providerDirectoryProvider);
    if (directory == null) return;
    setState(() {
      _error = null;
      _sending = true;
    });
    try {
      await directory.suggest(
        SharedProvider(
          kind: kind,
          name: _name.text.trim(),
          category: _category,
          parent: kind == ProviderKind.card ? _parent.text.trim() : null,
          website: _website.text.trim().isEmpty ? null : _website.text,
          logoUrl: _logo.text.trim().isEmpty ? null : _logo.text.trim(),
        ),
      );
    } on ProviderSuggestionError catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _sending = false;
        });
      }
      return;
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Couldn’t send it. Try again later.';
          _sending = false;
        });
      }
      return;
    }
    ref.invalidate(sharedProvidersProvider);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.pop(context, true);
    messenger?.showSnackBar(
      const SnackBar(content: Text('Sent for review. Only you see it now.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind;
    final categories = kind.categories;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(K.s5, 0, K.s5, K.s6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add a ${kind.noun} for everyone', style: K.title),
            const SizedBox(height: K.s1),
            Text(
              'Others can pick it once it’s reviewed. Share public details '
              'only, never a person’s name or account number.',
              style: K.small.copyWith(color: K.muted),
            ),
            const SizedBox(height: K.s4),
            TextField(
              key: const ValueKey('suggest-name'),
              controller: _name,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [LengthLimitingTextInputFormatter(80)],
              decoration: InputDecoration(
                labelText: switch (kind) {
                  ProviderKind.card => 'Card name',
                  ProviderKind.digitalGold => 'Platform name',
                  ProviderKind.lender => 'Lender name',
                  ProviderKind.bank => 'Bank name',
                },
              ),
            ),
            if (kind == ProviderKind.card) ...[
              const SizedBox(height: K.s2),
              TextField(
                key: const ValueKey('suggest-parent'),
                controller: _parent,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Issuing bank'),
              ),
            ],
            if (categories.isNotEmpty) ...[
              const SizedBox(height: K.s3),
              SheetSelectField<String>(
                key: const ValueKey('suggest-category'),
                value: _category,
                labelText: 'Type',
                searchable: false,
                options: [
                  for (final category in categories)
                    SheetSelectOption(value: category, label: category),
                ],
                onChanged: (value) => setState(() => _category = value),
              ),
            ],
            const SizedBox(height: K.s3),
            TextField(
              key: const ValueKey('suggest-website'),
              controller: _website,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Website (optional)',
                hintText: 'example.in',
                helperText: 'Its site icon becomes the logo.',
              ),
            ),
            const SizedBox(height: K.s3),
            TextField(
              key: const ValueKey('suggest-logo'),
              controller: _logo,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: kind == ProviderKind.card
                    ? 'Card image link (optional)'
                    : 'Logo link (optional)',
                hintText: 'https://…',
              ),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: K.s3),
              Text(
                error,
                key: const ValueKey('suggest-error'),
                style: K.small.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: K.s5),
            FilledButton(
              key: const ValueKey('suggest-send'),
              onPressed: _sending ? null : _send,
              child: Text(_sending ? 'Sending…' : 'Send for review'),
            ),
          ],
        ),
      ),
    );
  }
}
