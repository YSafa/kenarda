/// Metinde IBAN, kart, telefon, şifre veya kod gibi görünen bir şey varsa
/// adını döndürür. Telefonda çalışır, her Gemini isteğinden önce sorulur.
String? hassasBilgi(String metin) {
  final m = metin.replaceAll(RegExp(r'https?://\S+'), ' ');
  bool var_(String desen, {bool buyukKucuk = true}) =>
      RegExp(desen, caseSensitive: buyukKucuk, unicode: true).hasMatch(m);

  if (var_(r'(?<![\p{L}\d])TR\s?\d{2}(?:\s?\d){22}(?!\d)', buyukKucuk: false) ||
      var_(
        r'(?<![\p{L}\d])[A-Z]{2}\d{2}(?:\s?[A-Z0-9]{4}){3,7}(?:\s?[A-Z0-9]{1,3})?(?![\p{L}\d])',
      )) {
    return 'IBAN';
  }
  for (final aday in RegExp(
    r'(?<!\d)\d(?:[ -]?\d){12,18}(?!\d)',
  ).allMatches(m)) {
    if (_luhn(aday[0]!.replaceAll(RegExp(r'\D'), ''))) return 'kart numarası';
  }
  if (_telefon.hasMatch(m)) return 'telefon numarası';
  if (var_(
    r'(?:[şs]ifre|parola|password|passwd|pwd)\p{L}*\s*[:=]\s*\S+',
    buyukKucuk: false,
  )) {
    return 'şifre';
  }
  if (var_(
    r'(?:kod|code|pin|otp)\p{L}*\s*(?:[:=]|is)?\s*\d{4,8}(?!\d)',
    buyukKucuk: false,
  )) {
    return 'doğrulama kodu';
  }
  if (var_(r'(?<![\w-])(?:AIza[\w\-]{30,}|sk-[\w\-]{20,}|gh[pousr]_\w{30,})')) {
    return 'API anahtarı';
  }
  return null;
}

final _telefon = RegExp(
  r'(?<!\d)(?:\+?90[ -]?|0)?\(?5\d{2}\)?[ -]?\d{3}[ -]?\d{2}[ -]?\d{2}(?!\d)'
  r'|\+\d{1,3}(?:[ -]?\d){8,12}(?!\d)',
);

/// Yalnızca herkese açık web sayfalarında kullanılır:
/// iletişim numarası yüzünden bütün sayfa özetsiz kalmasın.
String telefonlariSil(String metin) => metin.replaceAll(_telefon, '[numara]');

bool _luhn(String rakamlar) {
  var toplam = 0;
  for (var i = 0; i < rakamlar.length; i++) {
    var n = int.parse(rakamlar[rakamlar.length - 1 - i]);
    if (i.isOdd) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    toplam += n;
  }
  return toplam % 10 == 0;
}
