import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../okuma/link.dart';
import '../sistem.dart';
import '../tema.dart';

/// Seçilebilen yazı; içindeki linklere dokununca açılır.
class LinkliMetin extends StatefulWidget {
  const LinkliMetin(this.metin, {super.key, required this.stil});

  final String metin;
  final TextStyle stil;

  @override
  State<LinkliMetin> createState() => _LinkliMetinState();
}

class _LinkliMetinState extends State<LinkliMetin> {
  final _dokunmalar = <TapGestureRecognizer>[];
  late List<InlineSpan> _parcalar = _bol();

  @override
  void didUpdateWidget(LinkliMetin eski) {
    super.didUpdateWidget(eski);
    if (eski.metin != widget.metin) _parcalar = _bol();
  }

  @override
  void dispose() {
    _birak();
    super.dispose();
  }

  void _birak() {
    for (final d in _dokunmalar) {
      d.dispose();
    }
    _dokunmalar.clear();
  }

  List<InlineSpan> _bol() {
    _birak();
    final m = widget.metin;
    final sonuc = <InlineSpan>[];
    var son = 0;
    for (final (bas, bit) in linkYerleri(m)) {
      final link = m.substring(bas, bit);
      final dokunma = TapGestureRecognizer()
        ..onTap = () => Sistem.linkAc(link).ignore();
      _dokunmalar.add(dokunma);
      sonuc
        ..add(TextSpan(text: m.substring(son, bas)))
        ..add(
          TextSpan(
            text: link,
            recognizer: dokunma,
            style: const TextStyle(
              color: Renkler.sari,
              decoration: TextDecoration.underline,
              decorationColor: Renkler.sari,
            ),
          ),
        );
      son = bit;
    }
    return sonuc..add(TextSpan(text: m.substring(son)));
  }

  @override
  Widget build(BuildContext context) =>
      SelectableText.rich(TextSpan(children: _parcalar), style: widget.stil);
}
