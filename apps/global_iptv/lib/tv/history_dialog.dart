// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import 'brand.dart';

/// Linha do histórico que se pode tirar.
class HistoryItem {
  const HistoryItem({required this.title, this.subtitle, required this.icon});
  final String title;
  final String? subtitle;
  final IconData icon;
}

/// Gerir o histórico de uma fila do ecrã inicial: tirar um item (ex.: um
/// conteúdo que não quer deixar à vista) ou apagar tudo. Funciona com o
/// comando: cima/baixo escolhe, OK tira.
Future<void> showHistoryDialog(
  BuildContext context, {
  required String title,
  required List<HistoryItem> items,
  required Future<void> Function(int index) onRemove,
  required Future<void> Function() onClearAll,
}) => showDialog<void>(
  context: context,
  builder: (_) => HistoryDialog(
    title: title,
    items: items,
    onRemove: onRemove,
    onClearAll: onClearAll,
  ),
);

class HistoryDialog extends StatefulWidget {
  const HistoryDialog({
    super.key,
    required this.title,
    required this.items,
    required this.onRemove,
    required this.onClearAll,
  });
  final String title;
  final List<HistoryItem> items;
  final Future<void> Function(int index) onRemove;
  final Future<void> Function() onClearAll;

  @override
  State<HistoryDialog> createState() => _HistoryDialogState();
}

class _HistoryDialogState extends State<HistoryDialog> {
  /// Índices originais que continuam na lista.
  late final List<int> left = [for (var i = 0; i < widget.items.length; i++) i];

  Future<void> remove(int original) async {
    await widget.onRemove(original);
    if (!mounted) return;
    setState(() => left.remove(original));
    if (left.isEmpty) Navigator.pop(context);
  }

  Future<void> clearAll() async {
    await widget.onClearAll();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr(widget.title)),
    content: SizedBox(
      width: 460,
      height: 380,
      child: ListView(
        children: [
          for (final (n, i) in left.indexed)
            ListTile(
              autofocus: n == 0,
              leading: Icon(widget.items[i].icon),
              title: Text(
                widget.items[i].title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: widget.items[i].subtitle == null
                  ? null
                  : Text(widget.items[i].subtitle!),
              trailing: const Icon(Icons.close),
              onTap: () => remove(i),
            ),
        ],
      ),
    ),
    actions: [
      TextButton.icon(
        onPressed: clearAll,
        icon: const Icon(Icons.delete_sweep_outlined),
        label: Text(tr('Apagar tudo')),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('Fechar')),
      ),
    ],
  );
}

/// Aviso no ecrã inicial enquanto o modo anónimo está ligado.
class PrivateModeBanner extends StatelessWidget {
  const PrivateModeBanner({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    decoration: BoxDecoration(
      color: Brand.accent.withAlpha(0x33),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Brand.accent),
    ),
    child: Row(
      children: [
        Icon(Icons.visibility_off, color: Brand.accent),
        SizedBox(width: 12),
        Expanded(
          child: Text(
            tr(
              'Modo anónimo: o que vir agora não fica em "Vistos recentemente" nem em "Continuar a ver" (até fechar a app).',
            ),
          ),
        ),
      ],
    ),
  );
}
