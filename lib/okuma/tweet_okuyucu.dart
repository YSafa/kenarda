import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'tweet.dart';

/// Tweetin neden okunamadığı.
sealed class OkumaHatasi implements Exception {
  const OkumaHatasi();
}

/// Sonra düzelebilir: yeniden denenir.
class GeciciHata extends OkumaHatasi {
  const GeciciHata({required this.internetYok});

  final bool internetYok;
}

/// Tweet silinmiş veya gizli: yeniden denemek boşuna.
class KaliciHata extends OkumaHatasi {
  const KaliciHata(this.neden);

  final String neden;
}

/// Tweet kaynağı. FxTwitter resmî değil, gerekirse yerine başkası yazılır.
abstract interface class TweetOkuyucu {
  /// Hata olursa yalnızca [OkumaHatasi] fırlatır.
  Future<TweetIcerigi> oku(String id);
}

typedef JsonYanit = ({int kod, Object? govde});

class FxTwitterOkuyucu implements TweetOkuyucu {
  const FxTwitterOkuyucu({this.getir = _agdanGetir});

  final Future<JsonYanit> Function(Uri adres) getir;

  @override
  Future<TweetIcerigi> oku(String id) async {
    try {
      return await _oku(id);
    } on TypeError {
      // FxTwitter yanıtının biçimi değişmiş; tekrar denemek düzeltmez.
      throw const KaliciHata('Tweet beklenmeyen bir biçimde geldi.');
    }
  }

  Future<TweetIcerigi> _oku(String id) async {
    // Çeviri servisi aksarsa tweet çevirisiz okunur.
    var ceviri = true;
    Map<String, Object?> veri;
    Map<String, Object?> ana;
    try {
      veri = await _iste('thread/$id', ceviri: true);
      ana = _denetle(veri);
    } on GeciciHata catch (h) {
      if (h.internetYok) rethrow;
      ceviri = false;
      veri = await _iste('thread/$id');
      ana = _denetle(veri);
    }
    final zincir = [
      for (final p in veri['thread'] as List? ?? const [])
        if (p is Map && p['type'] == 'status') p.cast<String, Object?>(),
    ];
    if (!zincir.any((p) => p['id'] == ana['id'])) zincir.add(ana);

    final parcalar = [
      for (final p in zincir)
        await _parca(p, ana: p['id'] == ana['id'], cevir: ceviri),
    ];
    return TweetIcerigi(parcalar, ceviriyeBakildi: ceviri);
  }

  Future<Map<String, Object?>> _iste(String yol, {bool ceviri = false}) async {
    final JsonYanit y;
    try {
      y = await getir(
        Uri.https(
          'api.fxtwitter.com',
          '/2/$yol',
          ceviri ? {'lang': 'tr'} : null,
        ),
      );
    } on SocketException {
      throw const GeciciHata(internetYok: true);
    } on TimeoutException {
      throw const GeciciHata(internetYok: false);
    } on IOException {
      throw const GeciciHata(internetYok: false);
    }
    final govde = y.govde;
    if (y.kod == 429 || y.kod >= 500 || govde is! Map) {
      throw const GeciciHata(internetYok: false);
    }
    return govde.cast();
  }

  /// Hata kodlarını ve "silinmiş" kayıtlarını ayıklar, tweeti döndürür.
  static Map<String, Object?> _denetle(Map<String, Object?> veri) {
    final kod = veri['code'];
    if (kod is int && (kod == 429 || kod >= 500)) {
      throw const GeciciHata(internetYok: false);
    }
    final tweet = veri['status'];
    if (tweet is Map && tweet['type'] == 'tombstone') {
      throw KaliciHata(switch (tweet['reason']) {
        'deleted' => 'Tweet silinmiş.',
        'suspended' => 'Hesap askıya alınmış.',
        'private' => 'Hesap gizli.',
        'blocked' => 'Hesap bu tweeti göstermiyor.',
        _ => 'Tweet görüntülenemiyor.',
      });
    }
    if (kod == 401) throw const KaliciHata('Hesap gizli.');
    if (kod == 404) throw const KaliciHata('Tweet silinmiş ya da bulunamadı.');
    if (tweet is! Map) throw KaliciHata('Tweet okunamadı (kod $kod).');
    return tweet.cast();
  }

  Future<TweetParcasi> _parca(
    Map<String, Object?> t, {
    bool ana = false,
    bool alintiyaBak = true,
    required bool cevir,
  }) async {
    final yazar = (t['author'] as Map?) ?? const {};
    final medya = (t['media'] as Map?) ?? const {};
    final makale = t['article'] as Map?;

    TweetParcasi? alinti;
    if (t['quote'] case final Map<dynamic, dynamic> q
        when alintiyaBak && q['type'] != 'tombstone') {
      alinti = await _parca(
        await _tamAlinti(q.cast(), ceviri: cevir),
        alintiyaBak: false,
        cevir: cevir,
      );
    }
    return TweetParcasi(
      ana: ana,
      kullanici: yazar['screen_name'] as String? ?? '',
      ad: yazar['name'] as String? ?? '',
      metin: (t['text'] as String? ?? '').trim(),
      ceviri: cevir ? await _ceviri(t) : '',
      makaleBasligi: (makale?['title'] as String? ?? '').trim(),
      makale: _makaleMetni(makale),
      gorseller: [
        for (final f in medya['photos'] as List? ?? const [])
          if (f is Map && f['url'] is String) f['url'] as String,
      ],
      videoSayisi: (medya['videos'] as List?)?.length ?? 0,
      alinti: alinti,
    );
  }

  /// Tweetin Türkçesi. Zincirdeki bazı tweetlerin çevirisi ilk yanıtta gelmiyor,
  /// tweet tek başına istenince geliyor. Gelmezse boş kalır, okuma bozulmaz.
  Future<String> _ceviri(Map<String, Object?> t) async {
    if (_hazirCeviri(t) case final hazir?) return hazir;
    final yazi = (t['text'] as String? ?? '')
        .replaceAll(RegExp(r'https?://\S+|[@#]\S+'), '')
        .trim();
    // 'und', 'zxx' ve 'q..' X'in "dil yok" işaretleri.
    final dil = t['lang'];
    if (yazi.isEmpty ||
        dil is! String ||
        dil == 'tr' ||
        dil == 'und' ||
        dil == 'zxx' ||
        dil.startsWith('q')) {
      return '';
    }
    try {
      final tek = _denetle(await _iste('status/${t['id']}', ceviri: true));
      return _hazirCeviri(tek) ?? '';
    } on OkumaHatasi {
      return '';
    }
  }

  static String? _hazirCeviri(Map<String, Object?> t) {
    final c = t['translation'];
    if (c is! Map || c['target_lang'] != 'tr' || c['source_lang'] == 'tr') {
      return null;
    }
    final yazi = c['text'];
    if (yazi is! String || yazi.trim().isEmpty) return null;
    return yazi.trim() == (t['text'] as String? ?? '').trim()
        ? ''
        : yazi.trim();
  }

  /// Alıntılanan makalenin gövdesi ilk yanıtta gelmez, ayrıca istenir.
  Future<Map<String, Object?>> _tamAlinti(
    Map<String, Object?> q, {
    required bool ceviri,
  }) async {
    final makale = q['article'] as Map?;
    if (makale == null || _bloklar(makale).isNotEmpty) return q;
    try {
      return _denetle(await _iste('status/${q['id']}', ceviri: ceviri));
    } on OkumaHatasi {
      return q; // Önizlemesiyle yetinilir, asıl tweet kaybolmaz.
    }
  }

  static List<Object?> _bloklar(Map<dynamic, dynamic> makale) =>
      (makale['content'] as Map?)?['blocks'] as List? ?? const [];

  static String _makaleMetni(Map<dynamic, dynamic>? makale) {
    if (makale == null) return '';
    final govde = [
      for (final b in _bloklar(makale))
        if (b is Map && b['text'] is String) (b['text'] as String).trim(),
    ].where((s) => s.isNotEmpty).join('\n\n');
    return govde.isNotEmpty
        ? govde
        : (makale['preview_text'] as String? ?? '').trim();
  }
}

Future<JsonYanit> _agdanGetir(Uri adres) async {
  final istemci = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..userAgent = 'link-notu/1.0';
  try {
    return await () async {
      final yanit = await (await istemci.getUrl(adres)).close();
      final metin = await yanit.transform(utf8.decoder).join();
      Object? govde;
      try {
        govde = jsonDecode(metin);
      } on FormatException {
        govde = null;
      }
      return (kod: yanit.statusCode, govde: govde);
    }().timeout(const Duration(seconds: 30));
  } finally {
    istemci.close(force: true);
  }
}
