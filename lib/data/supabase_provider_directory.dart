import 'package:supabase_flutter/supabase_flutter.dart';

import '../application/provider_directory.dart';
import '../domain/finance_providers.dart';
import 'bank_logo_sources.dart';

/// Reads and suggests rows in `provider_directory`. Row level security lets
/// anyone read approved rows and the signed-in person read and add their own
/// pending ones; only the dashboard approves.
class SupabaseProviderDirectory implements ProviderDirectory {
  SupabaseProviderDirectory(this._client);

  final SupabaseClient _client;
  List<SharedProvider>? _cached;
  String? _cachedFor;

  @override
  bool get canSuggest => _client.auth.currentUser != null;

  @override
  Future<List<SharedProvider>> load() async {
    final user = _client.auth.currentUser?.id;
    if (_cached case final cached? when _cachedFor == user) return cached;
    final rows = await _client
        .from('provider_directory')
        .select('kind, name, category, parent_name, website, logo_url, status')
        .order('name')
        .limit(2000);
    final providers = [for (final row in rows) ?_parse(row)];
    providers.forEach(rememberSharedProviderLogo);
    _cachedFor = user;
    return _cached = providers;
  }

  static SharedProvider? _parse(Map<String, dynamic> row) {
    final kind = ProviderKind.fromId(row['kind'] as String?);
    final name = (row['name'] as String?)?.trim() ?? '';
    if (kind == null || name.isEmpty) return null;
    String? text(String key) => switch ((row[key] as String?)?.trim()) {
      final value? when value.isNotEmpty => value,
      _ => null,
    };
    return SharedProvider(
      kind: kind,
      name: name,
      category: text('category'),
      parent: text('parent_name'),
      website: text('website'),
      logoUrl: text('logo_url'),
      pending: row['status'] != 'approved',
    );
  }

  @override
  Future<void> suggest(SharedProvider provider) async {
    if (!canSuggest) {
      throw const ProviderSuggestionError('Sign in with Google to share.');
    }
    final problem = checkProviderSuggestion(
      kind: provider.kind,
      name: provider.name,
      website: provider.website ?? '',
      logoUrl: provider.logoUrl ?? '',
      parent: provider.parent ?? '',
    );
    if (problem != null) throw ProviderSuggestionError(problem);
    final website = switch (provider.website) {
      final site? => websiteDomain(site),
      null => null,
    };
    try {
      await _client.from('provider_directory').insert({
        'kind': provider.kind.id,
        'name': provider.name.trim(),
        'category': ?provider.category,
        'parent_name': ?provider.parent?.trim(),
        'website': ?website,
        'logo_url': ?switch (provider.logoUrl?.trim()) {
          final url? when url.isNotEmpty => url,
          _ => null,
        },
      });
    } on PostgrestException catch (error) {
      throw ProviderSuggestionError(switch (error.code) {
        '23505' => 'Already suggested. It’s waiting for review.',
        'P0001' => 'Too many suggestions today. Try tomorrow.',
        '42P01' || 'PGRST205' => 'Sharing isn’t available yet.',
        _ => 'Couldn’t send it. Try again later.',
      });
    } on AuthException {
      throw const ProviderSuggestionError('Please sign in again to share.');
    }
    final pending = SharedProvider(
      kind: provider.kind,
      name: provider.name.trim(),
      category: provider.category,
      parent: provider.parent,
      website: website,
      logoUrl: provider.logoUrl,
      pending: true,
    );
    rememberSharedProviderLogo(pending);
    _cached = [...?_cached, pending];
  }
}
