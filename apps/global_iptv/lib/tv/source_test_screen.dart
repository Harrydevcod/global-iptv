import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/source_diagnostics.dart';
import '../core/source_store.dart';
import '../core/xtream.dart';
import 'home_widgets.dart';
import '../l10n/strings.dart';

/// "Testar a fonte": mede conta, catálogos e arranque do vídeo e diz se a
/// demora vem do servidor, da transferência ou do tratamento na app.
class SourceTestScreen extends StatefulWidget {
  const SourceTestScreen({
    super.key,
    this.store,
    this.clientFactory,
    this.probe,
  });
  final SourceStore? store;
  final XtreamClient Function(SavedSource source)? clientFactory;
  final StreamProbe? probe;

  @override
  State<SourceTestScreen> createState() => _SourceTestScreenState();
}

class _SourceTestScreenState extends State<SourceTestScreen> {
  List<SavedSource>? sources;
  String? loadError;
  int selected = 0;
  SourceDiagnostics? diagnostics;
  XtreamClient? client;
  bool running = false;
  bool finished = false;
  bool https = true;

  @override
  void initState() {
    super.initState();
    unawaited(readSources());
  }

  Future<void> readSources() async {
    try {
      final saved = await (widget.store ?? SourceStore()).read();
      if (mounted) setState(() => sources = saved);
    } catch (_) {
      if (mounted) {
        setState(() {
          sources = const [];
          loadError = tr('Não foi possível ler as contas guardadas.');
        });
      }
    }
  }

  @override
  void dispose() {
    diagnostics?.cancel();
    client?.close();
    super.dispose();
  }

  Future<void> start() async {
    final list = sources;
    if (list == null || list.isEmpty || running) return;
    final source = list[selected.clamp(0, list.length - 1)];
    client?.close();
    final XtreamClient active;
    try {
      active =
          widget.clientFactory?.call(source) ??
          XtreamClient(
            server: source.server,
            username: source.username,
            password: source.password,
          );
    } on XtreamException catch (e) {
      setState(() => loadError = e.message);
      return;
    }
    // Mede sempre o servidor, nunca a cópia local.
    active.cache = null;
    final run = SourceDiagnostics(active, probe: widget.probe);
    setState(() {
      client = active;
      diagnostics = run;
      https = active.base.scheme == 'https';
      running = true;
      finished = false;
      loadError = null;
    });
    await run.run(() {
      if (mounted) setState(() {});
    });
    if (mounted) {
      setState(() {
        running = false;
        finished = true;
      });
    }
  }

  void stop() {
    diagnostics?.cancel();
  }

  Future<void> copyReport() async {
    final run = diagnostics;
    if (run == null) return;
    await Clipboard.setData(
      ClipboardData(text: diagnosticReport(run.steps, https: https)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('Relatório copiado (sem dados da conta).'))),
    );
  }

  Widget stepTile(DiagnosticStep step) {
    final Widget icon;
    if (!step.done) {
      icon = const SizedBox.square(
        dimension: 22,
        child: CircularProgressIndicator(strokeWidth: 2.5),
      );
    } else if (step.error != null) {
      icon = const Icon(Icons.error_outline, color: Color(0xffef5350));
    } else {
      icon = const Icon(Icons.check_circle_outline, color: Color(0xff66bb6a));
    }
    final details =
        step.error ??
        (!step.done
            ? tr('A medir...')
            : step.video
            ? [
                tr('1.º bloco de vídeo {0}', [formatDuration(step.server)]),
                if (step.mbps != null)
                  '${step.mbps!.toStringAsFixed(1)} Mbit/s',
              ].join('   ')
            : [
                tr('servidor {0}', [formatDuration(step.server)]),
                tr('transferência {0}', [formatDuration(step.transfer)]),
                tr('tratamento {0}', [formatDuration(step.processing)]),
                if (step.bytes > 0) formatBytes(step.bytes),
                if (step.count != null) tr('{0} itens', [step.count]),
              ].join('   '));
    return ListTile(
      leading: icon,
      title: Text(tr(step.label)),
      subtitle: Text(details),
      trailing: step.done ? Text(formatDuration(step.total)) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = sources;
    final run = diagnostics;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Testar a fonte'))),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: ListView(
                  padding: homeSafePadding,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Text(
                        tr(
                          'Percorre a conta como um utilizador: categorias, uma categoria, catálogo completo e abertura de um canal, um filme e um episódio. Mostra se a demora vem do servidor, da transferência ou do tratamento na app. Pare qualquer vídeo antes (algumas contas só aceitam uma ligação).',
                        ),
                      ),
                    ),
                    if (list.isEmpty)
                      ListTile(
                        leading: const Icon(Icons.info_outline),
                        title: Text(
                          loadError ??
                              tr('Ainda não há contas Xtream guardadas.'),
                        ),
                      )
                    else ...[
                      if (list.length > 1)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: DropdownButton<int>(
                            value: selected,
                            isExpanded: true,
                            onChanged: running
                                ? null
                                : (value) =>
                                      setState(() => selected = value ?? 0),
                            items: [
                              for (var i = 0; i < list.length; i++)
                                DropdownMenuItem(
                                  value: i,
                                  child: Text(list[i].name),
                                ),
                            ],
                          ),
                        ),
                      if (loadError != null)
                        ListTile(
                          leading: const Icon(Icons.error_outline),
                          title: Text(loadError!),
                        ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              key: const ValueKey('iniciar-teste'),
                              autofocus: true,
                              onPressed: running ? null : start,
                              icon: const Icon(Icons.speed),
                              label: Text(
                                finished ? 'Repetir teste' : 'Iniciar teste',
                              ),
                            ),
                            if (running)
                              OutlinedButton(
                                onPressed: stop,
                                child: Text(tr('Parar')),
                              ),
                            if (finished && run != null)
                              OutlinedButton.icon(
                                key: const ValueKey('copiar-relatorio'),
                                onPressed: copyReport,
                                icon: const Icon(Icons.copy),
                                label: Text(tr('Copiar relatório')),
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (run != null) ...[
                      for (final step in run.steps) stepTile(step),
                      if (finished)
                        Card(
                          margin: const EdgeInsets.all(16),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('Resumo'),
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 8),
                                for (final note in diagnosticVerdict(run.steps))
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Text('• $note'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}
