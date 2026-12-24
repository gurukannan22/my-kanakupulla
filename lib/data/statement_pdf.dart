import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../application/device_services.dart';
import 'statement_layout.dart';

const _channel = MethodChannel('kanakupulla/pdf');

/// The words of a PDF and where they stand. Asks for a password when the file
/// has one, and reads a scan with on-device text recognition. Null when the
/// owner gives no password.
Future<List<PageWord>?> readStatementPdf(
  Uint8List bytes, {
  required AskPassword askPassword,
}) async {
  var password = '';
  var wrong = false;
  while (true) {
    final arguments = {'bytes': bytes, 'password': password};
    try {
      final read = await _channel.invokeMapMethod<String, Object?>(
        'words',
        arguments,
      );
      final words = _placed(
        (read!['texts']! as List).cast<String>(),
        read['places']! as Float64List,
      );
      // A scan can still carry a few words, such as an app's stamp.
      final digits = words.where((w) => w.text.contains(RegExp(r'\d')));
      return digits.length >= 6 ? words : await _recognise(arguments);
    } on PlatformException catch (error) {
      switch (error.code) {
        case 'password':
          final entered = await askPassword(wrong: wrong);
          if (entered == null) return null;
          password = entered;
          wrong = true;
        case 'pages':
          throw const FormatException(
            'This PDF is too long. Choose one for a shorter period.',
          );
        case 'pdf':
          throw const FormatException(
            'This PDF could not be read. Try a CSV or Excel file.',
          );
        default:
          rethrow;
      }
    }
  }
}

List<PageWord> _placed(List<String> texts, Float64List places) => [
  for (final (i, text) in texts.indexed)
    (
      page: places[i * 5].toInt(),
      left: places[i * 5 + 1],
      right: places[i * 5 + 2],
      middle: places[i * 5 + 3],
      height: places[i * 5 + 4],
      text: text,
    ),
];

Future<List<PageWord>> _recognise(Map<String, Object> arguments) async {
  final recognizer = TextRecognizer();
  try {
    final pages = await _channel.invokeListMethod<String>('scan', arguments);
    final words = <PageWord>[];
    for (final (page, path) in pages!.indexed) {
      final read = await recognizer.processImage(InputImage.fromFilePath(path));
      await File(path).delete();
      final found = [for (final block in read.blocks) ...block.lines];
      // A page laid slightly askew: level its lines before finding rows.
      final angles = [for (final line in found) ?line.angle]..sort();
      final degrees = angles.isEmpty ? 0.0 : angles[angles.length ~/ 2];
      final slope = degrees.abs() < 10 ? tan(degrees * pi / 180) : 0.0;
      for (final line in found) {
        for (final word in line.elements) {
          final box = word.boundingBox;
          words.add((
            page: page,
            left: box.left,
            right: box.right,
            middle: box.center.dy - box.center.dx * slope,
            // Letters without tails give a lower box than the line's.
            height: line.boundingBox.height,
            text: word.text,
          ));
        }
      }
    }
    return words;
  } finally {
    await recognizer.close();
    await _channel.invokeMethod<void>('clear');
  }
}
