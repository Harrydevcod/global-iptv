// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/strings.dart';

/// Ferramentas de diagnóstico, só com --dart-define=GLOBAL_DEV_TOOLS=true.
const devTools = bool.fromEnvironment('GLOBAL_DEV_TOOLS');

class ZapSample {
  const ZapSample(this.channel, this.time);
  final String channel;
  final Duration time;
}

/// Tempo de troca de canal (pedido → primeira imagem), últimas 200 medidas.
/// Fica só em memória: serve para comparar leitores e fontes numa sessão.
class ZapStats {
  static const capacity = 200;
  final _samples = <ZapSample>[];

  List<ZapSample> get samples => List.unmodifiable(_samples);

  void record(String channel, Duration time) {
    _samples.add(ZapSample(channel, time));
    if (_samples.length > capacity) _samples.removeAt(0);
  }

  void clear() => _samples.clear();

  /// Percentil (0–100) pelo método do valor mais próximo; null sem dados.
  Duration? percentile(int p) {
    if (_samples.isEmpty) return null;
    final sorted = [for (final s in _samples) s.time]..sort();
    final rank = ((p / 100) * sorted.length).ceil().clamp(1, sorted.length);
    return sorted[rank - 1];
  }

  Duration? get median => percentile(50);
  Duration? get p90 => percentile(90);

  /// Canais mais lentos (pior medida de cada canal), do mais lento.
  List<ZapSample> slowest([int count = 5]) {
    final worst = <String, ZapSample>{};
    for (final s in _samples) {
      final current = worst[s.channel];
      if (current == null || s.time > current.time) worst[s.channel] = s;
    }
    final list = worst.values.toList()
      ..sort((a, b) => b.time.compareTo(a.time));
    return list.take(count).toList();
  }
}

/// Medidas partilhadas pela app.
final zapStats = ZapStats();

/// Resumo para enviar ao suporte (nomes de canais, sem endereços).
String zapReport(ZapStats stats) => [
  'Troca de canal: ${stats.samples.length} medidas',
  'Mediana ${formatSeconds(stats.median)}, P90 ${formatSeconds(stats.p90)}',
  for (final s in stats.slowest()) '${s.channel}: ${formatSeconds(s.time)}',
].join('\n');

String formatSeconds(Duration? d) =>
    d == null ? '—' : '${(d.inMilliseconds / 1000).toStringAsFixed(2)} s';

/// Ecrã escondido com a mediana, o percentil 90 e os 5 canais mais lentos.
class ZapStatsScreen extends StatefulWidget {
  const ZapStatsScreen({super.key, ZapStats? stats}) : _stats = stats;
  final ZapStats? _stats;
  @override
  State<ZapStatsScreen> createState() => _ZapStatsScreenState();
}

class _ZapStatsScreenState extends State<ZapStatsScreen> {
  ZapStats get stats => widget._stats ?? zapStats;

  @override
  Widget build(BuildContext context) {
    final median = stats.median;
    final goal = median != null && median.inMilliseconds <= 1500;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Diagnóstico: troca de canal'))),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            tr('{0} medidas (máx. {1})', [
              stats.samples.length,
              ZapStats.capacity,
            ]),
          ),
          const SizedBox(height: 12),
          ListTile(
            title: Text(tr('Mediana')),
            subtitle: Text(goal ? 'Dentro da meta (< 1,5 s)' : 'Meta: < 1,5 s'),
            trailing: Text(formatSeconds(median)),
          ),
          ListTile(
            title: Text(tr('Percentil 90')),
            trailing: Text(formatSeconds(stats.p90)),
          ),
          const Divider(),
          Text(tr('Canais mais lentos')),
          for (final s in stats.slowest())
            ListTile(
              dense: true,
              title: Text(s.channel),
              trailing: Text(formatSeconds(s.time)),
            ),
          const SizedBox(height: 16),
          if (stats.samples.isEmpty)
            Text(
              tr(
                'Abra um canal em direto e troque de canal umas 20 vezes; os tempos aparecem aqui.',
              ),
            ),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const ValueKey('copiar-zapping'),
                autofocus: true,
                onPressed: stats.samples.isEmpty
                    ? null
                    : () => Clipboard.setData(
                        ClipboardData(text: zapReport(stats)),
                      ),
                icon: const Icon(Icons.copy),
                label: Text(tr('Copiar resultado')),
              ),
              OutlinedButton(
                onPressed: () => setState(stats.clear),
                child: Text(tr('Limpar medidas')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
