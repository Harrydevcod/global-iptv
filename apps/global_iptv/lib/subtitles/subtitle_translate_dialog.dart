import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/error_log.dart';
import 'subtitle_file.dart';
import 'subtitle_providers.dart';
import 'subtitle_settings.dart';
import 'subtitle_translate.dart';
import '../l10n/strings.dart';

/// Traduz a legenda para português com IA. Devolve a legenda traduzida, ou
/// null se o utilizador fechar.
Future<SubtitleDocument?> showTranslateDialog(
  BuildContext context,
  SubtitleDocument doc, {
  SubtitleSettings? settings,
  SubtitleHttp? http,
  Duration retryWait = const Duration(seconds: 20),
}) => showDialog<SubtitleDocument>(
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
  SubtitleTranslator? running;
  int done = 0;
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
          engineId = settings.aiProvider;
          keyField.text = settings.aiKey;
          editingKey = settings.aiKey.trim().isEmpty;
        });
      }),
    );
  }

  @override
  void dispose() {
    running?.cancel();
    keyField.dispose();
    super.dispose();
  }

  Future<void> start() async {
    if (keyField.text.trim().isEmpty) return;
    settings
      ..aiProvider = engineId
      ..aiKey = keyField.text.trim();
    unawaited(settings.save());
    final translator = SubtitleTranslator(
      // save() já trocou o fornecedor se a chave for do outro.
      engine: AiEngine.byId(settings.aiProvider),
      apiKey: settings.aiKey,
      http: widget.http,
      retryWait: widget.retryWait,
    );
    setState(() {
      running = translator;
      editingKey = false;
      done = 0;
      error = null;
    });
    try {
      final result = await translator.translate(
        widget.doc,
        target: target == 'pt-BR'
            ? 'português do Brasil'
            : 'português de Portugal',
        targetCode: target,
        onProgress: (d, _) {
          if (mounted) setState(() => done = d);
        },
      );
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      unawaited(
        errorLog.record(
          'Tradução ${translator.engine.name} '
          '(${translator.model}): $e',
          null,
          context: 'legendas',
        ),
      );
      if (!mounted) return;
      setState(() {
        running = null;
        error = SubtitleProviderException.describe(e);
      });
    }
  }

  Widget setup() {
    final engine = AiEngine.byId(engineId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          tr(
            '"{0}" tem {1} falas. A tradução usa uma IA gratuita com a sua chave, guardada só neste aparelho.',
            [widget.doc.label, widget.doc.cues.length],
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

  Widget progress() {
    final total = widget.doc.cues.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(tr('A traduzir {0} de {1} falas…', [done, total])),
        const SizedBox(height: 12),
        LinearProgressIndicator(value: total == 0 ? null : done / total),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () {
              running?.cancel();
              Navigator.pop(context);
            },
            child: Text(tr('Cancelar')),
          ),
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
          : running != null
          ? progress()
          : setup(),
    ),
  );
}
