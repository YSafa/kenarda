import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Dosyayı ele geçiren biri parolayı sınırsız deneyebilir, kısa olmamalı.
const enKisaParola = 10;

/// Yedek için yeni parola, iki kez sorulur. Vazgeçilirse null.
Future<String?> yeniParolaSor(BuildContext context) => showDialog<String>(
  context: context,
  barrierDismissible: false,
  builder: (_) => const _ParolaPenceresi(yeni: true),
);

/// Dosyadaki Önemli kayıtlarının parolası. Vazgeçilirse null.
Future<String?> yedekParolasiSor(BuildContext context, {String? hata}) =>
    showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ParolaPenceresi(yeni: false, hata: hata),
    );

class _ParolaPenceresi extends StatefulWidget {
  const _ParolaPenceresi({required this.yeni, this.hata});

  final bool yeni;
  final String? hata;

  @override
  State<_ParolaPenceresi> createState() => _ParolaPenceresiState();
}

class _ParolaPenceresiState extends State<_ParolaPenceresi> {
  final _parola = TextEditingController();
  final _tekrar = TextEditingController();
  late String? _hata = widget.hata;
  var _gorunur = false;

  @override
  void dispose() {
    _parola.dispose();
    _tekrar.dispose();
    super.dispose();
  }

  void _tamam() {
    final parola = _parola.text;
    final hata = parola.isEmpty
        ? 'Parolayı yaz'
        : !widget.yeni
        ? null
        : parola.length < enKisaParola
        ? 'En az $enKisaParola karakter olmalı'
        : parola != _tekrar.text
        ? 'İki parola aynı değil'
        : null;
    if (hata != null) return setState(() => _hata = hata);
    Navigator.of(context).pop(parola);
  }

  Widget _alan(TextEditingController c, String ipucu, {String? hata}) =>
      TextField(
        controller: c,
        autofocus: c == _parola,
        obscureText: !_gorunur,
        enableSuggestions: false,
        autocorrect: false,
        enableIMEPersonalizedLearning: false,
        style: metinYazisi(17, 25),
        decoration: InputDecoration(
          hintText: ipucu,
          errorText: hata,
          errorMaxLines: 2,
        ),
        onChanged: (_) => setState(() => _hata = null),
        textInputAction: widget.yeni && c == _parola
            ? TextInputAction.next
            : TextInputAction.done,
        onSubmitted: (_) {
          if (!widget.yeni || c == _tekrar) _tamam();
        },
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.yeni ? 'Yedek parolası' : 'Önemli kayıtların parolası'),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        Text(
          widget.yeni
              ? 'En az $enKisaParola karakter, birkaç kelimelik bir cümle '
                    'olabilir. Unutursan bu kayıtlar dosyadan açılamaz, '
                    'telefondan ayrı bir yere yaz.'
              : 'Bu dosyayı aktarırken belirlediğin parola.',
        ),
        _alan(_parola, 'Parola', hata: _hata),
        if (widget.yeni) _alan(_tekrar, 'Parola, yeniden'),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _gorunur = !_gorunur),
            child: Text(_gorunur ? 'Parolayı gizle' : 'Parolayı göster'),
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Vazgeç'),
      ),
      TextButton(
        style: TextButton.styleFrom(foregroundColor: Renkler.sari),
        onPressed: _tamam,
        child: const Text('Tamam'),
      ),
    ],
  );
}
