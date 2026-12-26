import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import '../l10n/strings.dart';
import 'brand.dart';

/// Propriedades do mpv lidas para as estatísticas.
const statsProperties = [
  'video-codec',
  'width',
  'height',
  'container-fps',
  'estimated-vf-fps',
  'video-bitrate',
  'audio-codec-name',
  'audio-bitrate',
  'hwdec-current',
  'frame-drop-count',
  'decoder-frame-drop-count',
  'demuxer-cache-duration',
  'speed',
  'cache-speed',
  'paused-for-cache',
];

double? _num(String? value) =>
    value == null || value.isEmpty ? null : double.tryParse(value);

String _mbps(double bitsPerSecond) =>
    '${(bitsPerSecond / 1e6).toStringAsFixed(1)} Mbit/s';

/// Linhas legíveis a partir das propriedades do mpv (as que faltarem não
/// aparecem). [firstFrame]: tempo desde o pedido até à primeira imagem.
List<(String, String)> statsLines(
  Map<String, String> p, {
  Duration? firstFrame,
  bool fromPreview = false,
}) {
  final lines = <(String, String)>[];
  final w = _num(p['width']), h = _num(p['height']);
  if (w != null && h != null && w > 0) {
    lines.add(('Resolução', '${w.toInt()}×${h.toInt()}'));
  }
  final fps = _num(p['estimated-vf-fps']) ?? _num(p['container-fps']);
  final codec = p['video-codec'] ?? '';
  if (codec.isNotEmpty || fps != null) {
    lines.add((
      'Vídeo',
      [
        if (codec.isNotEmpty) codec.split(' ').first,
        if (fps != null && fps > 0)
          '${fps.toStringAsFixed(fps % 1 == 0 ? 0 : 2)} fps',
      ].join('   '),
    ));
  }
  final hw = p['hwdec-current'] ?? '';
  lines.add((
    'Descodificação',
    hw.isEmpty || hw == 'no'
        ? tr('por software (CPU)')
        : tr('por hardware ({0})', [hw]),
  ));
  final vbr = _num(p['video-bitrate']);
  // Abaixo disto é estimativa errada do mpv (comum em .mp4): não mostra.
  if (vbr != null && vbr >= 200000) {
    lines.add((tr('Débito do vídeo'), _mbps(vbr)));
  }
  final audio = p['audio-codec-name'] ?? '';
  if (audio.isNotEmpty) lines.add(('Áudio', audio));
  final speed = _num(p['cache-speed']);
  if (speed != null) lines.add(('A receber', _mbps(speed * 8)));
  final cache = _num(p['demuxer-cache-duration']);
  if (cache != null) {
    lines.add(('Reserva', tr('{0} s de vídeo', [cache.toStringAsFixed(1)])));
    // No direto, a reserva é o atraso que a app acrescenta à emissão.
    lines.add((tr('Atraso da app'), '≈ ${cache.toStringAsFixed(1)} s'));
  }
  final rate = _num(p['speed']);
  if (rate != null && (rate - 1).abs() > 0.001) {
    lines.add((
      'Velocidade',
      '${rate.toStringAsFixed(2)}x (a apanhar o direto)',
    ));
  }
  final decoder = (_num(p['decoder-frame-drop-count']) ?? 0).toInt();
  final display = (_num(p['frame-drop-count']) ?? 0).toInt();
  lines.add((
    'Imagens perdidas',
    decoder + display == 0
        ? '0'
        : tr('{0} (descodificador {1}, ecrã {2})', [
            decoder + display,
            decoder,
            display,
          ]),
  ));
  if (p['paused-for-cache'] == 'yes') lines.add(('Estado', 'a carregar…'));
  if (firstFrame == null && fromPreview) {
    lines.add(('1.ª imagem', tr('já vinha a tocar da pré-visualização')));
  }
  if (firstFrame != null) {
    final ms = firstFrame.inMilliseconds;
    lines.add((
      '1.ª imagem',
      ms < 1000 ? '$ms ms' : '${(ms / 1000).toStringAsFixed(1)} s',
    ));
  }
  return lines;
}

int totalDrops(Map<String, String> p) =>
    ((_num(p['frame-drop-count']) ?? 0) +
            (_num(p['decoder-frame-drop-count']) ?? 0))
        .toInt();

/// Imagens perdidas por minuto desde que a caixa abriu (null antes de
/// 20 s, para não assustar com números de arranque).
String? dropRateText(int drops, Duration window) {
  if (window < const Duration(seconds: 20)) return null;
  final perMinute = drops / (window.inMilliseconds / 60000);
  final verdict = perMinute < 1
      ? 'bom'
      : perMinute < 10
      ? 'aceitável'
      : tr('a perder imagens');
  return tr('{0} por minuto ({1})', [perMinute.toStringAsFixed(1), verdict]);
}

/// Lê as propriedades do leitor (mpv). Vazio noutros leitores.
Future<Map<String, String>> readStats(Player player) async {
  final native = player.platform;
  if (native is! NativePlayer) return const {};
  final result = <String, String>{};
  for (final name in statsProperties) {
    try {
      result[name] = await native.getProperty(name);
    } catch (_) {}
  }
  return result;
}

/// Caixa de estatísticas por cima do vídeo, atualizada a cada segundo.
class PlayerStatsOverlay extends StatefulWidget {
  const PlayerStatsOverlay({
    super.key,
    required this.onClose,
    this.player,
    this.read,
    this.firstFrame,
    this.fromPreview = false,
    this.onSwitchDecoder,
  });
  final Player? player;

  /// O leitor veio da pré-visualização (já estava a tocar).
  final bool fromPreview;

  /// Para testes: em vez de mudar o mpv.
  final ValueChanged<bool>? onSwitchDecoder;
  final VoidCallback onClose;
  final Duration? firstFrame;

  /// Para testes: devolve as propriedades em vez de as ler do leitor.
  final Future<Map<String, String>> Function()? read;

  @override
  State<PlayerStatsOverlay> createState() => _PlayerStatsOverlayState();
}

class _PlayerStatsOverlayState extends State<PlayerStatsOverlay> {
  Map<String, String> props = const {};
  Timer? timer;
  final opened = Stopwatch()..start();
  int? baseDrops;
  bool software = false;
  String? originalHwdec;

  /// Troca entre placa gráfica e CPU para comparar imagens perdidas.
  Future<void> switchDecoder() async {
    final next = !software;
    final custom = widget.onSwitchDecoder;
    if (custom != null) {
      custom(next);
    } else {
      final native = widget.player?.platform;
      if (native is NativePlayer) {
        try {
          if (next) originalHwdec ??= await native.getProperty('hwdec');
          await native.setProperty(
            'hwdec',
            next ? 'no' : (originalHwdec ?? 'auto-safe'),
          );
        } catch (_) {}
      }
    }
    if (!mounted) return;
    setState(() {
      software = next;
      baseDrops = null; // Conta de novo a partir da troca.
      opened
        ..reset()
        ..start();
    });
  }

  @override
  void initState() {
    super.initState();
    unawaited(refresh());
    timer = Timer.periodic(const Duration(seconds: 1), (_) => refresh());
  }

  Future<void> refresh() async {
    final reader = widget.read;
    final player = widget.player;
    final value = reader != null
        ? await reader()
        : player != null
        ? await readStats(player)
        : const <String, String>{};
    if (!mounted) return;
    setState(() {
      props = value;
      if (value.isNotEmpty) baseDrops ??= totalDrops(value);
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lines = statsLines(
      props,
      firstFrame: widget.firstFrame,
      fromPreview: widget.fromPreview,
    );
    final base = baseDrops;
    final rate = base == null
        ? null
        : dropRateText(totalDrops(props) - base, opened.elapsed);
    if (rate != null) lines.add(('Perdidas agora', rate));
    const style = TextStyle(fontSize: 13, color: Colors.white, height: 1.4);
    return Container(
      key: const ValueKey('estatisticas-video'),
      constraints: const BoxConstraints(maxWidth: 360),
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 10),
      decoration: BoxDecoration(
        color: const Color(0xcc000000),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Brand.accent.withAlpha(0x55)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Estatísticas do vídeo'),
                  style: TextStyle(
                    color: Brand.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                tooltip: tr('Fechar estatísticas'),
                iconSize: 18,
                color: Colors.white70,
                onPressed: widget.onClose,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          for (final (label, value) in lines)
            Text('$label: $value', style: style),
          if (widget.player != null || widget.onSwitchDecoder != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 10),
              child: OutlinedButton(
                key: const ValueKey('trocar-descodificacao'),
                onPressed: switchDecoder,
                child: Text(
                  software
                      ? tr('Voltar à placa gráfica')
                      : tr('Testar descodificação por CPU'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
