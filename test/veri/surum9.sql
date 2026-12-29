-- 9. sürümün (uygulama 0.18.0) veritabanı. BU DOSYA DEĞİŞTİRİLMEZ:
-- sonraki her sürüm bu dosyayı notları kaybetmeden açabilmeli.
CREATE TABLE konular (
      id INTEGER PRIMARY KEY,
      ad TEXT NOT NULL,
      renk INTEGER NOT NULL,
      simge TEXT NOT NULL,
      sira INTEGER NOT NULL
    );
CREATE TABLE notlar (
      id INTEGER PRIMARY KEY,
      baslik TEXT NOT NULL,
      metin TEXT NOT NULL,
      durum TEXT NOT NULL,
      olusturma INTEGER NOT NULL,
      durum_tarihi INTEGER NOT NULL,
      acildi INTEGER NOT NULL
    , tur TEXT NOT NULL DEFAULT 'not', link TEXT, anahtar TEXT
    , toplu INTEGER NOT NULL DEFAULT 0, silindi INTEGER NOT NULL DEFAULT 0, hatirlatma TEXT NOT NULL DEFAULT '', hatirlatma_tarihi INTEGER NOT NULL DEFAULT 0);
CREATE TABLE not_konu (
      not_id INTEGER NOT NULL REFERENCES notlar (id) ON DELETE CASCADE,
      konu_id INTEGER NOT NULL REFERENCES konular (id) ON DELETE RESTRICT,
      PRIMARY KEY (not_id, konu_id)
    ) WITHOUT ROWID;
CREATE INDEX not_konu_konu ON not_konu (konu_id);
INSERT INTO konular VALUES (1, 'Claude ve yapay zekâ', 4280571622, 'isilti', 0);
INSERT INTO konular VALUES (4, 'Proje fikirleri', 4294955594, 'ampul', 3);
INSERT INTO konular VALUES (8, 'Kendi konum', 4286565362, 'etiket', 7);
INSERT INTO notlar VALUES (1, 'Başlıklı not', 'Işık ve gölge
ikinci satır', 'bakilacak', 1798300000000, 1798300000000, 1, 'not', NULL, NULL, 0, 0, '3,10', 1798330000000);
INSERT INTO notlar VALUES (2, '', 'https://x.com/ornek/status/1', 'denendi', 1798200000000, 1798310000000, 1, 'not', NULL, NULL, 0, 0, '3,10', 1798330000000);
INSERT INTO notlar VALUES (5, 'Yeni gelen', '', 'arsiv', 1798100000000, 1798320000000, 0, 'not', NULL, NULL, 0, 0, '3,10', 1798330000000);
INSERT INTO not_konu VALUES (1, 1);
INSERT INTO not_konu VALUES (1, 4);
INSERT INTO not_konu VALUES (2, 8);
INSERT INTO not_konu VALUES (5, 4);
CREATE UNIQUE INDEX notlar_anahtar ON notlar (anahtar) WHERE anahtar IS NOT NULL;
CREATE TABLE okumalar (
      not_id INTEGER PRIMARY KEY REFERENCES notlar (id) ON DELETE CASCADE,
      durum TEXT NOT NULL,
      neden TEXT NOT NULL DEFAULT '',
      deneme INTEGER NOT NULL DEFAULT 0,
      icerik TEXT
    );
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
    , anlar TEXT NOT NULL DEFAULT '[]');
INSERT INTO notlar VALUES (6, '', 'kendi yazım', 'bakilacak', 1798330000000, 1798330000000, 0, 'tweet', 'https://x.com/a/status/20?s=46', 'tweet:20', 0, 0, '5,14', 1798330000000);
INSERT INTO notlar VALUES (7, '', '', 'bakilacak', 1798330000000, 1798330000000, 0, 'youtube', 'https://youtu.be/dQw4w9WgXcQ', 'youtube:dQw4w9WgXcQ', 1798300000000, 0, '3,10', 1798330000000);
INSERT INTO not_konu VALUES (6, 1);
INSERT INTO okumalar VALUES (6, 'okundu', '', 0, '{"parcalar":[{"kullanici":"a","ad":"Deneme","metin":"Tweet metni","ana":true,"gorseller":["https://pbs.twimg.com/media/x.jpg"]}]}');
CREATE TABLE yorum_isleri (
      not_id INTEGER PRIMARY KEY REFERENCES notlar (id) ON DELETE CASCADE,
      durum TEXT NOT NULL,
      neden TEXT NOT NULL DEFAULT '',
      deneme INTEGER NOT NULL DEFAULT 0,
      basladi INTEGER
    , ayrintili INTEGER NOT NULL DEFAULT 0, islem TEXT);
CREATE TABLE ayarlar (
      ad TEXT PRIMARY KEY,
      deger TEXT NOT NULL
    ) WITHOUT ROWID;
INSERT INTO yorumlar VALUES (6, 'Hazır başlık', 'Hazır özet.', '["bir","iki"]', 'Faydası.', '', '{"eski":[1,4],"yeni":["Yeni ad"]}', 'model', 1798340000000, '[[5,"ilk an"],[65,"ikinci an"]]');
INSERT INTO yorum_isleri VALUES (6, 'bekliyor', '', 0, NULL, 1, 'is-1');
INSERT INTO ayarlar VALUES ('ilgiAlani', 'oyun yapıyorum');
INSERT INTO okumalar VALUES (7, 'okundu', '', 0, '{"video":{"baslik":"Video adı","kanal":"Kanal","sure":65}}');
INSERT INTO yorum_isleri VALUES (7, 'onayBekliyor', '', 0, NULL, 0, NULL);
INSERT INTO notlar VALUES (8, 'Silinmiş not', 'atılan yazı', 'bakilacak', 1798330000000, 1798330000000, 1, 'not', NULL, NULL, 0, 1798340000000, '3', 1798330000000);
INSERT INTO not_konu VALUES (8, 1);
CREATE TABLE ekler (
      id INTEGER PRIMARY KEY,
      not_id INTEGER NOT NULL REFERENCES notlar (id) ON DELETE CASCADE,
      dosya TEXT NOT NULL,
      ad TEXT NOT NULL,
      tur TEXT NOT NULL,
      boyut INTEGER NOT NULL
    );
INSERT INTO ekler VALUES (1, 1, '0123456789abcdef0123456789abcdef.png', 'ekran.png', 'image/png', 1000);
INSERT INTO ekler VALUES (2, 8, 'ffffffffffffffffffffffffffffffff.pdf', 'silinmiş.pdf', 'application/pdf', 2000);
PRAGMA user_version = 9;
