import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('R8 ML Kit, latin gardé, scripts absents ignorés', () {
    final regles = File('android/app/proguard-rules.pro').readAsStringSync();

    expect(
      regles,
      contains('-keep class com.google.mlkit.vision.text.latin.** { *; }'),
    );
    for (final script in ['chinese', 'devanagari', 'japanese', 'korean']) {
      expect(
        regles,
        contains('-dontwarn com.google.mlkit.vision.text.$script.**'),
        reason: 'script $script absent, R8 doit ignorer ses classes',
      );
    }
  });

  test('OCR application, script latin seulement', () {
    final ocr = File('lib/services/ocr_recu_io.dart').readAsStringSync();

    expect(ocr, contains('TextRecognitionScript.latin'));
    for (final script in ['chinese', 'devanagari', 'japanese', 'korean']) {
      expect(ocr, isNot(contains('TextRecognitionScript.$script')));
    }
  });
}
