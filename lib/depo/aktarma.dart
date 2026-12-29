import 'dart:io';

import 'package:sqflite/sqflite.dart';

import 'depo.dart';
import 'veritabani.dart';

/// Seçilen dosya yedek olarak kullanılamıyor. [neden] kullanıcıya gösterilir.
class GecersizYedek implements Exception {
  const GecersizYedek(this.neden);

  final String neden;
}

/// Otomatik yedeğin sınırı 25 MB, bundan önce uyarılır.
const yedekUyariSiniri = 20 * 1024 * 1024;

String yedekDosyaAdi(DateTime an) {
  String iki(int n) => '$n'.padLeft(2, '0');
  return 'kenarda-${an.year}-${iki(an.month)}-${iki(an.day)}.kenarda';
}

/// "0,1 MB"
String boyutYazisi(int bayt) {
  final mb = bayt / (1024 * 1024);
  return '${(mb < 0.1 ? 0.1 : mb).toStringAsFixed(1).replaceAll('.', ',')} MB';
}

/// Dosyaya aktarılacak kopyayı [klasor] içinde hazırlar. [onemli], Önemli
/// kayıtlarının parolayla şifrelenmiş hali; yalnızca bu kopyaya yazılır.
Future<File> yedekHazirla(
  Depo depo,
  String klasor, {
  DatabaseFactory? fabrika,
  String? onemli,
}) async {
  final dosya = File('$klasor/${yedekDosyaAdi(depo.simdi())}');
  // VACUUM INTO var olan dosyanın üstüne yazmaz.
  if (dosya.existsSync()) dosya.deleteSync();
  await depo.kopyala(dosya.path);
  if (onemli != null) {
    final db = await (fabrika ?? databaseFactory).openDatabase(
      dosya.path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      await db.execute('CREATE TABLE $_onemliTablosu (kutu TEXT NOT NULL)');
      await db.insert(_onemliTablosu, {'kutu': onemli});
    } finally {
      await db.close();
    }
  }
  return dosya;
}

const _onemliTablosu = 'onemli_yedek';

/// Dosyadaki şifreli Önemli kayıtları, yoksa null.
Future<String?> onemliKutusu(Database kaynak) async {
  final tablo = await kaynak.query(
    'sqlite_master',
    where: "type = 'table' AND name = ?",
    whereArgs: [_onemliTablosu],
  );
  if (tablo.isEmpty) return null;
  final satirlar = await kaynak.query(_onemliTablosu, limit: 1);
  return satirlar.firstOrNull?['kutu'] as String?;
}

/// [yol] dosyasını denetler, eski sürümdense yenisine taşır ve [islem]'e verir.
/// Dosya geçici bir kopya olmalı: iş bitince silinir.
Future<T> yedegiAc<T>(
  DatabaseFactory fabrika,
  String yol,
  Future<T> Function(Database kaynak) islem,
) async {
  Database? kaynak;
  try {
    await _denetle(fabrika, yol);
    kaynak = await veritabaniAc(fabrika, yol, tekOrnek: false);
    return await islem(kaynak);
  } on DatabaseException {
    throw const GecersizYedek('Dosya bozuk, okunamadı.');
  } finally {
    await kaynak?.close();
    geciciyiSil(yol);
  }
}

/// Ek yedeği .zip, not yedeği veritabanıdır.
Future<bool> zipMi(String yol) async {
  final dosya = await File(yol).open();
  try {
    final bas = await dosya.read(2);
    return String.fromCharCodes(bas) == 'PK';
  } finally {
    await dosya.close();
  }
}

/// SQLite'ın dosyanın yanına bıraktıklarıyla birlikte siler.
void geciciyiSil(String yol) {
  for (final ek in const ['', '-journal', '-wal', '-shm']) {
    final f = File('$yol$ek');
    if (f.existsSync()) f.deleteSync();
  }
}

Future<void> _denetle(DatabaseFactory fabrika, String yol) async {
  const imza = 'SQLite format 3';
  final dosya = await File(yol).open();
  final List<int> bas;
  try {
    bas = await dosya.read(imza.length);
  } finally {
    await dosya.close();
  }
  if (String.fromCharCodes(bas) != imza) {
    throw const GecersizYedek('Bu bir Kenarda yedeği değil.');
  }

  final db = await fabrika.openDatabase(
    yol,
    options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
  );
  try {
    final tablolar = {
      for (final s in await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      ))
        s['name'],
    };
    final surum = await db.getVersion();
    if (surum < 1 || !tablolar.containsAll(['notlar', 'konular', 'not_konu'])) {
      throw const GecersizYedek('Bu bir Kenarda yedeği değil.');
    }
    if (surum > gocusler.length) {
      throw const GecersizYedek(
        'Dosya daha yeni bir Kenarda sürümünden. Önce uygulamayı güncelle.',
      );
    }
    final sonuc = await db.rawQuery('PRAGMA integrity_check');
    if (sonuc.first.values.first != 'ok') {
      throw const GecersizYedek('Dosya bozuk, okunamadı.');
    }
  } finally {
    await db.close();
  }
}
