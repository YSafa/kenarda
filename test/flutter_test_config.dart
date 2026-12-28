import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Taşma testleri gerçek yazı genişliğiyle çalışsın diye fontları yükler.
Future<void> testExecutable(FutureOr<void> Function() testler) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final (aile, dosya) in const [
    ('Bricolage Grotesque', 'BricolageGrotesque.ttf'),
    ('Figtree', 'Figtree.ttf'),
  ]) {
    final veri = File('assets/fonts/$dosya').readAsBytesSync();
    await (FontLoader(
      aile,
    )..addFont(Future.value(ByteData.sublistView(veri)))).load();
  }
  await testler();
}
