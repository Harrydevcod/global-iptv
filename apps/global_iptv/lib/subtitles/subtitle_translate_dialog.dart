import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'subtitle_file.dart';
import 'subtitle_providers.dart';
import 'subtitle_settings.dart';
import 'subtitle_translate.dart';
import '../l10n/strings.dart';

/// Tradução escolhida na janela: corre no leitor, em segundo plano.
class SubtitleTranslationJob {
  const SubtitleTranslationJob({
    required this.translator,
    required this.target,
    required this.targetCode,
  });
  final SubtitleTranslator translator;

  /// Língua por extenso (para a IA) e código (ex.: pt-PT).
  final String target, targetCode;
}

/// Escolhe língua e chave para traduzir a legenda com IA. Devolve a
/// tradução a fazer, ou null se o utilizador fechar.
Future<SubtitleTranslationJob?> showTranslateDialog(
  BuildContext context,
  SubtitleDocument doc, {
  SubtitleSettings? settings,
  SubtitleHttp? http,
  Duration retryWait = const Duration(seconds: 20),
}) => showDialog<SubtitleTranslationJob>(
  context: context,
  barrierDismissible: false,
  builder: (_) => SubtitleTranslateDialog(
    doc: doc,
    settings: settings ?? subtitleSettings,
    http: http,
    retryWait: retryWait,
  ),
);

class SubtitleTranslateDialog extends StatefulWidget {
  const SubtitleTranslateDialog({
    super.key,
    required this.doc,
    required this.settings,
    this.http,
    this.retryWait = const Duration(seconds: 20),
  });
  final SubtitleDocument doc;
  final SubtitleSettings settings;
  final SubtitleHttp? http;
  final Duration retryWait;
  @override
  State<SubtitleTranslateDialog> createState() =>
      _SubtitleTranslateDialogState();
}

class _SubtitleTranslateDialogState extends State<SubtitleTranslateDialog> {
  final keyField = TextEditingController();
  bool loading = true, editingKey = false;
  String engineId = 'gemini';
  String target = 'pt-PT';
  String? error;

  SubtitleSettings get settings => widget.settings;

  @override
  void initState() {
    super.initState();
    unawaited(
      settings.load().then((_) {
        if (!mounted) return;
        setState(() {
          loading = false;
          engineId = settings.translateWith;
          keyField.text = settings.keyFor(engineId);
          editingKey = keyField.text.trim().isEmpty;
        });
      }),
    );
  }

  @override
  void dispose() {
    keyField.dispose();
    super.dispose();
  }

  Future<void> start() async {
    if (keyField.text.trim().isEmpty) return;
    final key = keyField.text.trim();
    // Guardar não pode prender a janela (o armazenamento seguro do Windows
    // às vezes demora): espera no máximo 2 s.
    await settings
        .saveTranslate(engineId, key)
        .timeout(const Duration(seconds: 2), onTimeout: () {});
    if (!mounted) return;
    final translator = SubtitleTranslator(
      // saveTranslate() já trocou o motor se a chave for de outro.
      engine: AiEngine.byId(settings.translateEngine),
      apiKey: key,
      http: widget.http,
      retryWait: widget.retryWait,
    );
    Navigator.pop(
      context,
      SubtitleTranslationJob(
        translator: translator,
        target: target == 'pt-BR'
            ? 'português do Brasil'
            : 'português de Portugal',
        targetCode: target,
      ),
    );
  }

  Widget setup() {
    final engine = AiEngine.byId(engineId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          tr(
            '"{0}" tem {1} falas. A tradução usa um serviço gratuito (Gemini, Groq ou DeepL) com a sua chave, guardada só neste aparelho.',
            [widget.doc.label, widget.doc.cues.length],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          tr(
            'A legenda traduzida aparece no vídeo à medida que avança e fica guardada neste aparelho.',
          ),
        ),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'pt-PT', label: Text(tr('Português (PT)'))),
            ButtonSegment(value: 'pt-BR', label: Text(tr('Português (BR)'))),
          ],
          selected: {target},
          onSelectionChanged: (s) => setState(() => target = s.first),
        ),
        const SizedBox(height: 12),
        if (editingKey) ...[
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'gemini', label: Text(tr('Gemini'))),
              ButtonSegment(value: 'groq', label: Text(tr('Groq'))),
              ButtonSegment(value: 'deepl', label: Text(tr('DeepL'))),
            ],
            selected: {engineId},
            onSelectionChanged: (s) => setState(() {
              engineId = s.first;
              final saved = settings.keyFor(engineId);
              if (saved.isNotEmpty) keyField.text = saved;
            }),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: keyField,
            decoration: InputDecoration(
              labelText: tr('Chave {0}', [engine.name]),
              helperText: engine.keyHelp,
            ),
          ),
        ] else
          Row(
            children: [
              Expanded(child: Text(tr('Motor: {0}', [engine.name]))),
              TextButton(
                onPressed: () => setState(() => editingKey = true),
                child: Text(tr('Mudar chave')),
              ),
            ],
          ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(error!, style: const TextStyle(color: Color(0xffff8a65))),
        ],
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('Fechar')),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: start,
              icon: const Icon(Icons.translate),
              label: Text(tr('Traduzir')),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr('Traduzir legenda')),
    content: SizedBox(
      width: 520,
      child: loading
          ? const Center(child: CircularProgressIndicator())
          : setup(),
    ),
  );
}
