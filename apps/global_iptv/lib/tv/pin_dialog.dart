// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/strings.dart';
import 'brand.dart';

/// Pede um PIN de 4 algarismos com teclado no ecrã (funciona com o comando,
/// com as teclas numéricas do comando e com toque). Devolve null se cancelar.
Future<String?> askPin(
  BuildContext context, {
  String title = 'Introduza o PIN',
  String? message,
}) => showDialog<String>(
  context: context,
  builder: (_) => PinDialog(title: title, message: message),
);

class PinDialog extends StatefulWidget {
  const PinDialog({super.key, required this.title, this.message});
  final String title;
  final String? message;
  @override
  State<PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<PinDialog> {
  String digits = '';

  void add(int d) {
    if (digits.length >= 4) return;
    setState(() => digits = '$digits$d');
    if (digits.length == 4) Navigator.pop(context, digits);
  }

  void back() {
    if (digits.isEmpty) return;
    setState(() => digits = digits.substring(0, digits.length - 1));
  }

  KeyEventResult onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final id = event.logicalKey.keyId;
    for (final base in [
      LogicalKeyboardKey.digit0,
      LogicalKeyboardKey.numpad0,
    ]) {
      final d = id - base.keyId;
      if (d >= 0 && d <= 9) {
        add(d);
        return KeyEventResult.handled;
      }
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      back();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    Widget key(String label, VoidCallback onTap, {bool autofocus = false}) =>
        SizedBox(
          width: 72,
          height: 56,
          child: OutlinedButton(
            autofocus: autofocus,
            onPressed: onTap,
            child: Text(tr(label), style: const TextStyle(fontSize: 22)),
          ),
        );
    return Focus(
      onKeyEvent: onKey,
      child: AlertDialog(
        title: Text(tr(widget.title)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.message != null) ...[
              Text(tr(widget.message!)),
              const SizedBox(height: 12),
            ],
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 4; i++)
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      i < digits.length ? Icons.circle : Icons.circle_outlined,
                      size: 18,
                      color: Brand.accent,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            for (final row in const [
              [1, 2, 3],
              [4, 5, 6],
              [7, 8, 9],
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    for (final d in row)
                      key('$d', () => add(d), autofocus: d == 1),
                  ],
                ),
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                key('⌫', back),
                key('0', () => add(0)),
                key('✕', () => Navigator.pop(context)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
