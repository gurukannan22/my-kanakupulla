import 'dart:convert';

import 'package:cryptography/dart.dart';

String statementFingerprint(DateTime date, String title, int signed) =>
    base64Url.encode(
      utf8.encode(
        jsonEncode([date.toIso8601String().substring(0, 10), title, signed]),
      ),
    );

String statementOverlapDigest(String signature) =>
    base64Url.encode(const DartSha256().hashSync(utf8.encode(signature)).bytes);
