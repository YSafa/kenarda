import 'package:sqflite/sqflite.dart';

/// Dosya adı değişirse android/app/src/main/res/xml/yedek_*.xml de değişmeli.
const veritabaniDosyasi = 'kenarda.db';

typedef Gocus = Future<void> Function(DatabaseExecutor db);

/// Sürüm numarası -> o sürüme geçiren adım.
///
/// Yayınlanmış bir adım ASLA değiştirilmez, yeni değişiklik yeni sürümle eklenir.
/// Yeni sürüm eklenince test/depo_test.dart içindeki eski dosya testleri
/// notların kaybolmadığını denetler.
final Map<int, Gocus> gocusler = {
  1: _surum1,
  2: _surum2,
  3: _surum3,
  4: _surum4,
  5: _surum5,
  6: _surum6,
  7: _surum7,
  8: _surum8,
  9: _surum9,
};

Future<void> _surum1(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE konular (
      id INTEGER PRIMARY KEY,
      ad TEXT NOT NULL,
      renk INTEGER NOT NULL,
      simge TEXT NOT NULL,
      sira INTEGER NOT NULL
    )''');
  await db.execute('''
    CREATE TABLE notlar (
      id INTEGER PRIMARY KEY,
      baslik TEXT NOT NULL,
      metin TEXT NOT NULL,
      durum TEXT NOT NULL,
      olusturma INTEGER NOT NULL,
      durum_tarihi INTEGER NOT NULL,
      acildi INTEGER NOT NULL
    )''');
  await db.execute('''
    CREATE TABLE not_konu (
      not_id INTEGER NOT NULL REFERENCES notlar (id) ON DELETE CASCADE,
      konu_id INTEGER NOT NULL REFERENCES konular (id) ON DELETE RESTRICT,
      PRIMARY KEY (not_id, konu_id)
    ) WITHOUT ROWID''');
  await db.execute('CREATE INDEX not_konu_konu ON not_konu (konu_id)');

  const ilkKonular = [
    ('Claude ve yapay zekâ', 0xFF2456E6, 'isilti'),
    ('Oyun geliştirme', 0xFF8ED6B8, 'oyunKolu'),
    ('Site ve tasarım', 0xFFFF9A3D, 'yerlesim'),
    ('Proje fikirleri', 0xFFFFD24A, 'ampul'),
    ('Ders ve kariyer', 0xFF0F6B50, 'kitap'),
    ('İzle ve oyna', 0xFFF7A6C4, 'oynat'),
    ('Günlük hayat', 0xFFB9A5FF, 'ev'),
  ];
  for (final (sira, (ad, renk, simge)) in ilkKonular.indexed) {
    await db.insert('konular', {
      'ad': ad,
      'renk': renk,
      'simge': simge,
      'sira': sira,
    });
  }
}

/// Tweet ve YouTube linkleri. Eski notlar olduğu gibi düz not kalır.
Future<void> _surum2(DatabaseExecutor db) async {
  await db.execute(
    "ALTER TABLE notlar ADD COLUMN tur TEXT NOT NULL DEFAULT 'not'",
  );
  await db.execute('ALTER TABLE notlar ADD COLUMN link TEXT');
  await db.execute('ALTER TABLE notlar ADD COLUMN anahtar TEXT');
  // Aynı tweet iki kez kaydedilemez.
  await db.execute(
    'CREATE UNIQUE INDEX notlar_anahtar ON notlar (anahtar) '
    'WHERE anahtar IS NOT NULL',
  );
  await db.execute('''
    CREATE TABLE okumalar (
      not_id INTEGER PRIMARY KEY REFERENCES notlar (id) ON DELETE CASCADE,
      durum TEXT NOT NULL,
      neden TEXT NOT NULL DEFAULT '',
      deneme INTEGER NOT NULL DEFAULT 0,
      icerik TEXT
    )''');
  // Yapay zekânın yazdığı özet ve öneriler.
  await db.execute('''
    CREATE TABLE yorumlar (
      not_id INTEGER PRIMARY KEY REFERENCES notlar (id) ON DELETE CASCADE,
      baslik TEXT NOT NULL,
      ozet TEXT NOT NULL,
      ayrinti TEXT NOT NULL,
      fayda TEXT NOT NULL,
      dikkat TEXT NOT NULL,
      oneriler TEXT NOT NULL,
      model TEXT NOT NULL,
      tarih INTEGER NOT NULL
    )''');
}

/// Özet sırası ve ayarlar. API anahtarı burada DURMAZ (bkz. AnahtarDeposu).
Future<void> _surum3(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE yorum_isleri (
      not_id INTEGER PRIMARY KEY REFERENCES notlar (id) ON DELETE CASCADE,
      durum TEXT NOT NULL,
      neden TEXT NOT NULL DEFAULT '',
      deneme INTEGER NOT NULL DEFAULT 0,
      basladi INTEGER
    )''');
  await db.execute('''
    CREATE TABLE ayarlar (
      ad TEXT PRIMARY KEY,
      deger TEXT NOT NULL
    ) WITHOUT ROWID''');
}

/// Videodaki önemli anlar. Önceden kaydedilmiş videoların başlığı okunur ama
/// özetleri kullanıcıya sorulmadan istenmez.
Future<void> _surum4(DatabaseExecutor db) async {
  await db.execute(
    "ALTER TABLE yorumlar ADD COLUMN anlar TEXT NOT NULL DEFAULT '[]'",
  );
  await db.execute(
    'INSERT INTO okumalar (not_id, durum) '
    "SELECT id, 'bekliyor' FROM notlar WHERE tur = 'youtube' "
    'AND id NOT IN (SELECT not_id FROM okumalar)',
  );
  await db.execute(
    'INSERT INTO yorum_isleri (not_id, durum) '
    "SELECT id, 'onayBekliyor' FROM notlar WHERE tur = 'youtube' "
    'AND id NOT IN (SELECT not_id FROM yorum_isleri)',
  );
}

/// Kullanıcının istediği ayrıntılı özet, yavaş modelle ve ayrı sırada.
Future<void> _surum5(DatabaseExecutor db) => db.execute(
  'ALTER TABLE yorum_isleri ADD COLUMN ayrintili INTEGER NOT NULL DEFAULT 0',
);

/// Google'da süren ayrıntılı özetin numarası. Uygulama kapansa da sonucu
/// sonradan alınır.
Future<void> _surum6(DatabaseExecutor db) =>
    db.execute('ALTER TABLE yorum_isleri ADD COLUMN islem TEXT');

/// Toplu aktarılan notların aktarılma anı, milisaniye. Diğerlerinde 0.
Future<void> _surum7(DatabaseExecutor db) => db.execute(
  'ALTER TABLE notlar ADD COLUMN toplu INTEGER NOT NULL DEFAULT 0',
);

/// Son silinenler ve nota özel hatırlatma günleri. Eski notlar 3. ve 10. günde
/// hatırlatılmaya devam eder.
Future<void> _surum8(DatabaseExecutor db) async {
  await db.execute(
    'ALTER TABLE notlar ADD COLUMN silindi INTEGER NOT NULL DEFAULT 0',
  );
  await db.execute(
    "ALTER TABLE notlar ADD COLUMN hatirlatma TEXT NOT NULL DEFAULT ''",
  );
  await db.execute(
    'ALTER TABLE notlar ADD COLUMN hatirlatma_tarihi INTEGER NOT NULL DEFAULT 0',
  );
  await db.execute(
    "UPDATE notlar SET hatirlatma = '3,10', hatirlatma_tarihi = durum_tarihi",
  );
}

/// Notlara eklenen görüntü ve dosyalar. Dosyaların kendisi veritabanında
/// değil, `files/ekler` klasöründedir.
Future<void> _surum9(DatabaseExecutor db) => db.execute('''
    CREATE TABLE ekler (
      id INTEGER PRIMARY KEY,
      not_id INTEGER NOT NULL REFERENCES notlar (id) ON DELETE CASCADE,
      dosya TEXT NOT NULL,
      ad TEXT NOT NULL,
      tur TEXT NOT NULL,
      boyut INTEGER NOT NULL
    )''');

/// Veritabanını açar, gerekiyorsa son sürüme taşır. Var olan veriyi hiç silmez.
Future<Database> veritabaniAc(
  DatabaseFactory fabrika,
  String yol, {
  Map<int, Gocus>? adimlar,
  bool tekOrnek = true,
}) {
  final gecerli = adimlar ?? gocusler;
  Future<void> uygula(Database db, int eski, int yeni) async {
    for (var s = eski + 1; s <= yeni; s++) {
      await gecerli[s]!(db);
    }
  }

  return fabrika.openDatabase(
    yol,
    options: OpenDatabaseOptions(
      version: gecerli.length,
      singleInstance: tekOrnek,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, yeni) => uygula(db, 0, yeni),
      onUpgrade: uygula,
      onDowngrade: (_, eski, yeni) => throw StateError(
        'Veritabanı daha yeni bir sürümden ($eski > $yeni), dokunulmadı.',
      ),
    ),
  );
}
