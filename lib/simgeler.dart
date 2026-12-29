import 'package:material_ui/material_ui.dart';

/// Tasarımdaki çizgi simgeler, 24x24 alanda çizilir.
enum Simge {
  ara,
  kapat,
  geri,
  arti,
  isilti,
  oyunKolu,
  yerlesim,
  ampul,
  kitap,
  oynat,
  ev,
  kilit,
  etiket,
  ucNokta,
  tik,
  ayar,
  eksi,
}

class SimgeCizimi extends StatelessWidget {
  const SimgeCizimi(
    this.simge, {
    super.key,
    this.boyut = 30,
    this.kalinlik = 2,
    required this.renk,
  });

  final Simge simge;
  final double boyut;
  final double kalinlik;
  final Color renk;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(boyut),
    painter: _SimgeCizer(simge, kalinlik, renk),
  );
}

class _SimgeCizer extends CustomPainter {
  _SimgeCizer(this.simge, this.kalinlik, this.renk);

  final Simge simge;
  final double kalinlik;
  final Color renk;

  static void _cizgi(Path p, double x1, double y1, double x2, double y2) => p
    ..moveTo(x1, y1)
    ..lineTo(x2, y2);

  static void _daire(Path p, double x, double y, double r) =>
      p.addOval(Rect.fromCircle(center: Offset(x, y), radius: r));

  static void _kutu(
    Path p,
    double x,
    double y,
    double g,
    double y2,
    double r,
  ) => p.addRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, g, y2), Radius.circular(r)),
  );

  Path get _yol {
    final p = Path();
    switch (simge) {
      case Simge.ara:
        _daire(p, 11, 11, 7);
        _cizgi(p, 16.5, 16.5, 21, 21);
      case Simge.kapat:
        _cizgi(p, 6, 6, 18, 18);
        _cizgi(p, 18, 6, 6, 18);
      case Simge.geri:
        p
          ..moveTo(15, 5)
          ..lineTo(8, 12)
          ..lineTo(15, 19);
      case Simge.eksi:
        _cizgi(p, 5, 12, 19, 12);
      case Simge.arti:
        _cizgi(p, 12, 5, 12, 19);
        _cizgi(p, 5, 12, 19, 12);
      case Simge.isilti:
        _cizgi(p, 12, 3, 12, 8);
        _cizgi(p, 12, 16, 12, 21);
        _cizgi(p, 3, 12, 8, 12);
        _cizgi(p, 16, 12, 21, 12);
        _cizgi(p, 6, 6, 9, 9);
        _cizgi(p, 15, 15, 18, 18);
        _cizgi(p, 18, 6, 15, 9);
        _cizgi(p, 9, 15, 6, 18);
      case Simge.oyunKolu:
        _kutu(p, 2.5, 6.5, 19, 11, 5.5);
        _cizgi(p, 8, 10, 8, 14);
        _cizgi(p, 6, 12, 10, 12);
        _daire(p, 15, 13.3, 0.3);
        _daire(p, 17.6, 10.7, 0.3);
      case Simge.yerlesim:
        _kutu(p, 3, 4, 18, 16, 3);
        _cizgi(p, 3, 9, 21, 9);
        _cizgi(p, 9, 9, 9, 20);
      case Simge.ampul:
        _cizgi(p, 9, 18, 15, 18);
        _cizgi(p, 10, 21, 14, 21);
        p
          ..moveTo(8, 14.5)
          ..arcToPoint(
            const Offset(16, 14.5),
            radius: const Radius.circular(6),
            largeArc: true,
          )
          ..relativeCubicTo(-0.7, 0.6, -1, 1.2, -1, 2)
          ..lineTo(9, 16.5)
          ..relativeCubicTo(0, -0.8, -0.3, -1.4, -1, -2)
          ..close();
      case Simge.kitap:
        for (final yon in const [1.0, -1.0]) {
          double x(double v) => 12 + (v - 12) * yon;
          p
            ..moveTo(x(4), 5)
            ..lineTo(x(10), 5)
            ..arcToPoint(
              Offset(x(12), 7),
              radius: const Radius.circular(2),
              clockwise: yon > 0,
            )
            ..lineTo(x(12), 20)
            ..arcToPoint(
              Offset(x(10), 18),
              radius: const Radius.circular(2),
              clockwise: yon < 0,
            )
            ..lineTo(x(4), 18)
            ..close();
        }
      case Simge.oynat:
        _daire(p, 12, 12, 9);
        p
          ..moveTo(10, 8.5)
          ..lineTo(15.5, 12)
          ..lineTo(10, 15.5)
          ..close();
      case Simge.ev:
        p
          ..moveTo(4, 11)
          ..lineTo(12, 4)
          ..lineTo(20, 11)
          ..lineTo(20, 18)
          ..arcToPoint(const Offset(18, 20), radius: const Radius.circular(2))
          ..lineTo(6, 20)
          ..arcToPoint(const Offset(4, 18), radius: const Radius.circular(2))
          ..close()
          ..moveTo(10, 20)
          ..lineTo(10, 14.5)
          ..lineTo(14, 14.5)
          ..lineTo(14, 20);
      case Simge.kilit:
        _kutu(p, 5, 11, 14, 10, 3);
        p
          ..moveTo(8, 11)
          ..lineTo(8, 8)
          ..arcToPoint(const Offset(16, 8), radius: const Radius.circular(4))
          ..lineTo(16, 11);
      case Simge.etiket:
        p
          ..moveTo(4, 5.5)
          ..arcToPoint(const Offset(5.5, 4), radius: const Radius.circular(1.5))
          ..lineTo(12, 4)
          ..lineTo(20.5, 12.5)
          ..lineTo(12.5, 20.5)
          ..lineTo(4, 12)
          ..close();
        _daire(p, 8.5, 8.5, 0.5);
      case Simge.ucNokta:
        _cizgi(p, 5, 12, 5.01, 12);
        _cizgi(p, 12, 12, 12.01, 12);
        _cizgi(p, 19, 12, 19.01, 12);
      case Simge.tik:
        p
          ..moveTo(5, 12.5)
          ..lineTo(10, 17.5)
          ..lineTo(19, 7);
      case Simge.ayar:
        for (final (y, x) in const [(6.0, 15.0), (12.0, 9.0), (18.0, 14.0)]) {
          _cizgi(p, 4, y, x - 2.2, y);
          _cizgi(p, x + 2.2, y, 20, y);
          _daire(p, x, y, 2.2);
        }
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawPath(
      _yol,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = kalinlik
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = renk,
    );
  }

  @override
  bool shouldRepaint(_SimgeCizer eski) =>
      eski.simge != simge || eski.renk != renk || eski.kalinlik != kalinlik;
}
