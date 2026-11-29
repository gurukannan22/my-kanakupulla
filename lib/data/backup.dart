import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

final _cipher = AesGcm.with256bits();
Future<SecretKey> _key(String password, List<int> salt, [int iterations = 210000]) =>
    Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

Future<String> sealBackup((String, String) input) async {
  if (input.$2.isEmpty) {
    throw const FormatException('Passphrase cannot be empty');
  }
  const iterations = 210000;
  final random = Random.secure(),
      salt = List.generate(16, (_) => random.nextInt(256));
  final box = await _cipher.encrypt(
    utf8.encode(input.$1),
    secretKey: await _key(input.$2, salt, iterations),
    aad: utf8.encode('kanakupulla-1:${base64.encode(salt)}:$iterations'),
  );
  return jsonEncode({
    'format': 'kanakupulla-1',
    'kdf': 'pbkdf2-sha256',
    'iterations': iterations,
    'salt': base64.encode(salt),
    'data': base64.encode(box.concatenation()),
  });
}

Future<String> openBackup((String, String) input) async {
  final j = jsonDecode(input.$1);
  if (j is! Map || j['format'] != 'kanakupulla-1') {
    throw const FormatException('Unsupported backup');
  }
  final saltRaw = j['salt'];
  final dataRaw = j['data'];
  if (saltRaw is! String || dataRaw is! String) {
    throw const FormatException('Malformed backup payload');
  }
  final salt = base64.decode(saltRaw);
  if (salt.length != 16) {
    throw const FormatException('Invalid backup salt');
  }
  final iterations = (j['iterations'] as num?)?.toInt() ?? 210000;
  final SecretBox box;
  try {
    box = SecretBox.fromConcatenation(
      base64.decode(dataRaw),
      nonceLength: 12,
      macLength: 16,
    );
  } on ArgumentError {
    throw const FormatException('Truncated backup payload');
  }
  final key = await _key(input.$2, salt, iterations);
  final aad = j.containsKey('kdf')
      ? utf8.encode('kanakupulla-1:$saltRaw:$iterations')
      : const <int>[];
  return utf8.decode(
    await _cipher.decrypt(box, secretKey: key, aad: aad),
  );
}
