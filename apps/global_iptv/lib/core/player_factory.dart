import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'audio_prefs.dart';
import 'stream_quality.dart';

/// Memória para o vídeo já descarregado. Filmes e séries leem muito à
/// frente (evita parar a meio para "carregar a parte seguinte"); canais em
/// direto ficam com pouco, para o zapping ser rápido.
int bufferBytesFor({required bool vod, TargetPlatform? platform}) {
  final p = platform ?? defaultTargetPlatform;
  final mobile = p == TargetPlatform.android || p == TargetPlatform.iOS;
  if (!vod) return 32 * 1024 * 1024;
  return (mobile ? 96 : 256) * 1024 * 1024;
}

/// Propriedades do mpv aplicadas a cada leitor.
Map<String, String> mpvTuning({
  required bool vod,
  required int bufferBytes,
  String hlsBitrate = 'max',
  bool sharpen = false,
  bool lowLatency = false,
}) {
  final quick = lowLatency && !vod;
  final mib = bufferBytes ~/ (1024 * 1024);
  return {
    'cache': 'yes',
    // Ler até 10 min à frente nos filmes (limitado pela memória acima).
    'cache-secs': vod ? '600' : (quick ? '5' : '20'),
    'demuxer-readahead-secs': vod ? '600' : (quick ? '5' : '20'),
    'demuxer-max-bytes': '${mib}MiB',
    // Direto: guarda ~1 min do que já passou para recuar 10 s (pausar o
    // direto e voltar atrás sem pedir nada ao servidor).
    'demuxer-max-back-bytes': vod ? '48MiB' : (quick ? '8MiB' : '32MiB'),
    if (!vod && !quick) 'force-seekable': 'yes',
    // Se o buffer esvaziar, espera 3 s de vídeo antes de continuar, em vez
    // de andar aos solavancos.
    'cache-pause-wait': vod ? '3' : (quick ? '0.5' : '1'),
    // Baixa latência: o HLS começa no segmento mais recente (o ffmpeg
    // começa 3 atrás por defeito, ~6 a 18 s de atraso a mais).
    if (quick) 'demuxer-lavf-o': 'live_start_index=-1',
    'network-timeout': '30',
    // HLS com várias qualidades: pedir sempre a melhor (ou a mais leve em
    // Poupar dados). O mpv escolhe pelo BANDWIDTH de cada variante.
    'hls-bitrate': hlsBitrate,
    // PC: ampliar 720p/1080p para ecrãs grandes com mais nitidez e tirar
    // os "degraus" de cor dos canais com pouco débito (custo baixo na GPU).
    if (sharpen) 'scale': 'spline36',
    if (sharpen) 'cscale': 'spline36',
    if (sharpen) 'dscale': 'mitchell',
    if (sharpen) 'deband': 'yes',
    // Direto: analisar menos do fluxo antes de mostrar a 1.ª imagem
    // (o ffmpeg lê até 5 s/5 MB por defeito; medido 2,5 s de arranque).
    if (!vod) 'demuxer-lavf-analyzeduration': '1',
    if (!vod) 'demuxer-lavf-probesize': '1000000',
    // Servidores Xtream cortam muitas vezes a ligação a meio do ficheiro:
    // o ffmpeg volta a ligar e continua no mesmo ponto.
    'stream-lavf-o':
        'reconnect=1,reconnect_streamed=1,reconnect_on_network_error=1,'
        'reconnect_delay_max=5',
  };
}

/// Melhorar a imagem no PC (não em Poupar dados nem em Android/TV, onde
/// a GPU é fraca e o ecrã já faz o seu próprio redimensionamento).
bool sharpenImage({TargetPlatform? platform}) {
  final p = platform ?? defaultTargetPlatform;
  final desktop =
      p == TargetPlatform.windows ||
      p == TargetPlatform.linux ||
      p == TargetPlatform.macOS;
  return desktop && qualityPrefs.mode != QualityMode.saver;
}

/// Cria um leitor já afinado para direto ou para filmes/séries.
Player createPlayer({required bool vod}) {
  final bytes = bufferBytesFor(vod: vod);
  final player = Player(configuration: PlayerConfiguration(bufferSize: bytes));
  unawaited(tunePlayer(player, vod: vod, bufferBytes: bytes));
  return player;
}

Future<void> tunePlayer(
  Player player, {
  required bool vod,
  required int bufferBytes,
}) async {
  final native = player.platform;
  if (native is! NativePlayer) return;
  // Som: graves, equalizador e mistura do 5.1 com o canal dos graves.
  unawaited(audioPrefs.attach(player));
  final tuning = mpvTuning(
    vod: vod,
    bufferBytes: bufferBytes,
    hlsBitrate: qualityPrefs.hlsBitrate,
    sharpen: sharpenImage(),
    lowLatency: qualityPrefs.lowLatency,
  );
  for (final entry in tuning.entries) {
    try {
      await native.setProperty(entry.key, entry.value);
    } catch (_) {
      // Propriedade não suportada nesta versão do mpv: ignora.
    }
  }
}

/// Passagem do leitor da pré-visualização para o ecrã inteiro: o vídeo
/// continua sem voltar a ligar ao servidor (nem a carregar de novo).
class PlayerHandoff<T> {
  PlayerHandoff({
    required this.release,
    this.timeout = const Duration(seconds: 10),
  });

  /// Fecha o leitor se ninguém o levar a tempo.
  final void Function(T value) release;
  final Duration timeout;

  /// Avisado quando um leitor fica à espera (ex.: a lista volta a mostrar
  /// a pré-visualização desse vídeo).
  void Function(Uri url)? onOffered;

  Uri? _wanted, _url;
  T? _value;
  Timer? _expire;

  /// Chamado antes de fechar a pré-visualização para maximizar [url].
  void request(Uri url) => _wanted = url;

  /// A pré-visualização pergunta ao fechar se deve entregar o leitor.
  bool wants(Uri url) => _wanted == url;

  /// A pré-visualização entrega o leitor (em vez de o fechar).
  void offer(Uri url, T value) {
    _drop();
    _wanted = null;
    _url = url;
    _value = value;
    _expire = Timer(timeout, _drop);
    onOffered?.call(url);
  }

  /// O ecrã inteiro leva o leitor se for o mesmo vídeo.
  T? take(Uri url) {
    final value = _value;
    if (value == null || _url != url) return null;
    _expire?.cancel();
    _value = null;
    _url = null;
    return value;
  }

  /// Fecha já o leitor à espera (outro vídeo começou: não toca por baixo).
  void clear() => _drop();

  void _drop() {
    _expire?.cancel();
    final value = _value;
    _value = null;
    _url = null;
    if (value != null) release(value);
  }
}

/// Evita leitores repetidos quando se clica várias vezes durante a
/// passagem entre a pré-visualização e o ecrã inteiro (som a dobrar).
class PlayerGate {
  PlayerGate({this.settle = const Duration(milliseconds: 1200)});

  final Duration settle;
  int _open = 0;
  DateTime? _last;

  /// Há um leitor de ecrã inteiro aberto, ou um acabou de abrir/fechar.
  bool get busy {
    if (_open > 0) return true;
    final last = _last;
    return last != null && DateTime.now().difference(last) < settle;
  }

  /// Nenhum leitor aberto, mas um acabou de fechar ou de ser pedido.
  bool get justChanged => _open == 0 && busy;

  /// Um clique vai abrir o ecrã inteiro.
  void opening() => _last = DateTime.now();

  /// Abre só se não houver um leitor a abrir/aberto (cliques repetidos).
  bool tryOpen() {
    if (busy) return false;
    opening();
    return true;
  }

  void opened() => _open++;

  /// Leitores de ecrã inteiro abertos agora.
  int get openCount => _open;

  /// Testes: começa sem leitores nem cliques recentes.
  void reset() {
    _open = 0;
    _last = null;
  }

  void closed() {
    if (_open > 0) _open--;
    _last = DateTime.now();
  }
}

final playerGate = PlayerGate();

final playerHandoff = PlayerHandoff<(Player, VideoController)>(
  release: (value) => unawaited(value.$1.dispose()),
);

/// Caminho inverso: ao sair do ecrã inteiro, o vídeo continua a tocar na
/// pré-visualização da lista (sem recarregar).
final previewReturn = PlayerHandoff<(Player, VideoController)>(
  release: (value) => unawaited(value.$1.dispose()),
);
