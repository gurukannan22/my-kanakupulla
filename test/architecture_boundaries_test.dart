import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('production imports point toward domain and application contracts', () {
    final lib = Directory('lib').absolute;
    const allowedLayers = {
      'domain': {'domain'},
      'application': {'application', 'domain'},
      'data': {'data', 'application', 'domain'},
      'ui': {'ui', 'application', 'domain'},
    };
    const allowedPackages = {
      'domain': <String>{},
      'application': {'cryptography'},
      'ui': {
        'flutter',
        'flutter_riverpod',
        'flutter_localizations',
        'flutter_svg',
        'google_fonts',
      },
    };
    final directives = RegExp(
      r"""^\s*(?:import|export|part)\s+['"]([^'"]+)['"]""",
      multiLine: true,
    );

    for (final file in lib.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final relativePath = file.uri.path.substring(lib.uri.path.length);
      final layer = relativePath.split('/').first;
      final allowed = allowedLayers[layer];
      if (allowed == null) continue;

      for (final match in directives.allMatches(file.readAsStringSync())) {
        final uri = match.group(1)!;
        final reason = '$relativePath depends on $uri';
        if (uri.startsWith('dart:')) {
          if (layer == 'application' || layer == 'domain') {
            expect(uri, isNot(anyOf('dart:ui', 'dart:io')), reason: reason);
          }
          continue;
        }
        if (uri.startsWith('package:') &&
            !uri.startsWith('package:finance_app/')) {
          final packages = allowedPackages[layer];
          if (packages != null) {
            expect(
              packages,
              contains(uri.split('/').first.substring(8)),
              reason: reason,
            );
          }
          continue;
        }

        final dependency = uri.startsWith('package:')
            ? uri.substring('package:finance_app/'.length)
            : file.uri.resolve(uri).path.substring(lib.uri.path.length);
        expect(allowed, contains(dependency.split('/').first), reason: reason);
      }
    }
  });
}
