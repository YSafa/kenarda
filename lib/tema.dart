import 'package:material_ui/material_ui.dart';

abstract final class Renkler {
  static const zemin = Color(0xFF0F151B);
  static const kart = Color(0xFF1D2833);
  static const metin = Color(0xFFF2F5F8);
  static const ikincil = Color(0xFFA9B7C4);
  static const kartIkincil = Color(0xFFC9D3DC);
  static const kesikCizgi = Color(0xFF8594A1);
  static const koyuMetin = Color(0xFF13202C);
  static const beyaz = Color(0xFFFFFFFF);
  static const sari = Color(0xFFFFD24A);
}

/// Konu renkleri. İlk 7'si başlangıç konularının, kalanlar yeni konular için.
const konuRenkleri = [
  Color(0xFF2456E6),
  Color(0xFF8ED6B8),
  Color(0xFFFF9A3D),
  Color(0xFFFFD24A),
  Color(0xFF0F6B50),
  Color(0xFFF7A6C4),
  Color(0xFFB9A5FF),
  Color(0xFF7FCBF2),
  Color(0xFFFF8A7A),
  Color(0xFFC9DB74),
  Color(0xFF8A3FA0),
  Color(0xFFB23A3A),
];

/// Zeminde daha okunaklı olan yazı rengi: beyaz veya koyu.
Color okunurYaziRengi(Color zemin) {
  double oran(Color yazi) {
    final a = zemin.computeLuminance() + 0.05;
    final b = yazi.computeLuminance() + 0.05;
    return a > b ? a / b : b / a;
  }

  return oran(Renkler.beyaz) >= oran(Renkler.koyuMetin)
      ? Renkler.beyaz
      : Renkler.koyuMetin;
}

const koseYaricapi = 24.0;
const kenarBoslugu = 20.0;
const dokunmaAlani = 48.0;

// Fontlar değişken (variable) olduğu için kalınlık fontVariations ile verilir.
// fontWeight de verilirse Flutter harfleri yapay olarak kalınlaştırabilir.
TextStyle _stil(
  String aile,
  double boyut,
  double satir,
  double kalinlik, {
  double harfAraligi = 0,
  List<FontVariation> ek = const [],
}) => TextStyle(
  fontFamily: aile,
  fontSize: boyut,
  height: satir / boyut,
  leadingDistribution: TextLeadingDistribution.even,
  letterSpacing: harfAraligi * boyut,
  fontVariations: [FontVariation('wght', kalinlik), ...ek],
);

/// Bricolage Grotesque. Tasarımdaki dar harfler fontun en büyük optik
/// boyutundan (opsz 96) geliyor, genişlikler ölçülerek eşleştirildi.
TextStyle baslikYazisi(double boyut, double satir, {double kalinlik = 600}) =>
    _stil(
      'Bricolage Grotesque',
      boyut,
      satir,
      kalinlik,
      harfAraligi: kalinlik == 700 ? -0.02 : 0,
      ek: const [FontVariation('opsz', 96)],
    );

/// Figtree.
TextStyle metinYazisi(double boyut, double satir, {bool kalin = false}) =>
    _stil('Figtree', boyut, satir, kalin ? 600 : 400);

final kenardaTemasi = ThemeData(
  brightness: Brightness.dark,
  scaffoldBackgroundColor: Renkler.zemin,
  fontFamily: 'Figtree',
  colorScheme: const ColorScheme.dark(
    surface: Renkler.zemin,
    onSurface: Renkler.metin,
    primary: Renkler.beyaz,
    onPrimary: Renkler.koyuMetin,
  ),
  textSelectionTheme: const TextSelectionThemeData(
    cursorColor: Renkler.sari,
    selectionColor: Color(0x66FFD24A),
    selectionHandleColor: Renkler.sari,
  ),
  dialogTheme: DialogThemeData(
    backgroundColor: Renkler.kart,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(koseYaricapi),
    ),
    titleTextStyle: baslikYazisi(22, 27).copyWith(color: Renkler.metin),
    contentTextStyle: metinYazisi(16, 23).copyWith(color: Renkler.metin),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      foregroundColor: Renkler.metin,
      minimumSize: const Size(64, dokunmaAlani),
      textStyle: metinYazisi(16, 23, kalin: true),
    ),
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: Renkler.zemin,
    showDragHandle: true,
  ),
  snackBarTheme: SnackBarThemeData(
    backgroundColor: Renkler.kart,
    contentTextStyle: metinYazisi(15, 21).copyWith(color: Renkler.metin),
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  ),
);
