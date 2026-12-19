import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:media_kit/media_kit.dart';

/// Predefinições do som (como no equalizador do telemóvel).
enum SoundPreset {
  enhanced('Melhorado', 4, 2, false, false),
  normal('Original', 0, 0, false, false),
  bass('Graves', 7, 1, false, false),
  bassMax('Graves fortes', 11, 2, false, false),
  cinema('Cinema', 5, 3, true, false),
  night('Noite', 2, 2, true, true),
  voice('Voz', -2, 4, true, false),
  custom('Personalizado', 0, 0, false, false);

  const SoundPreset(
    this.label,
    this.bassGain,
    this.trebleGain,
    this.levels,
    this.compress,
  );
  final String label;

  /// Ganho dos graves e dos agudos em dB.
  final double bassGain, trebleGain;

  /// Aproxima o volume das partes baixas e altas (diálogos audíveis).
  final bool levels;

  /// Comprime os estrondos (ver à noite sem acordar a casa).
  final bool compress;
}

/// Bandas do equalizador da música (as mesmas do Spotify).
const eqBands = <double>[60, 150, 400, 1000, 2400, 15000];

String eqBandLabel(double hz) => hz >= 1000
    ? '${(hz / 1000).toStringAsFixed(hz % 1000 == 0 ? 0 : 1).replaceAll('.', ',')} kHz'
    : '${hz.toStringAsFixed(0)} Hz';

/// Equalizador do leitor de música, com predefinições.
enum MusicEq {
  off('Desligado', [0, 0, 0, 0, 0, 0]),
  bassBoost('Reforço de graves', [7, 5, 1, 0, 0, 0]),
  pop('Pop', [-1, 2, 4, 3, 0, -1]),
  rock('Rock', [5, 3, -2, 0, 3, 4]),
  hipHop('Hip-hop', [6, 4, 0, 1, -1, 2]),
  electronic('Eletrónica', [5, 4, 0, -1, 2, 4]),
  kizomba('Kizomba e zouk', [6, 4, 1, 0, 1, 2]),
  jazz('Jazz', [3, 2, -1, 1, 2, 3]),
  classical('Clássica', [4, 2, -1, 0, 2, 4]),
  acoustic('Acústico', [3, 2, 1, 1, 2, 2]),
  vocal('Voz', [-2, -1, 2, 4, 3, 0]),
  custom('Personalizado', [0, 0, 0, 0, 0, 0]);

  const MusicEq(this.label, this.gains);
  final String label;
  final List<double> gains;
}

/// Filtros de áudio do mpv para estes ajustes (vazio = sem filtros).
String soundFilter({
  required double bass,
  required double treble,
  bool loud = false,
  bool night = false,
  List<double> bands = const [],
  Set<String>? available,
}) {
  // O mpv de cada aparelho traz filtros diferentes (o do Windows vem sem
  // quase nenhum). Um filtro que falte deita abaixo o som e o vídeo, por
  // isso só se usa o que existe, com alternativas equivalentes.
  bool has(String f) => available == null || available.contains(f);
  String? pick(List<String> options) => options.where(has).firstOrNull;
  final low = pick(const ['bass', 'lowshelf']);
  final high = pick(const ['treble', 'highshelf']);
  final peak = has('equalizer') ? 'equalizer' : null;
  String n(double v) => v.toStringAsFixed(1);
  final limiter = has('alimiter');
  // Sem limitador, um reforço grande distorce: fica no máximo em +8 dB.
  double cap(double g) => limiter ? g : g.clamp(-12, 8).toDouble();
  // Sem prateleiras (Android e Windows só trazem o "equalizer"), os graves e
  // os agudos fazem-se com um pico largo (2 oitavas) nos mesmos sítios.
  String? shelf(String? name, double g, num f, double w, {required num at}) =>
      name != null
      ? '$name=g=${n(cap(g))}:f=$f:w=$w'
      : peak != null
      ? '$peak=f=$at:t=o:w=2:g=${n(cap(g))}'
      : null;
  final chain = <String?>[
    // Graves: prateleira abaixo dos ~100 Hz (bombo, baixo, explosões).
    if (bass != 0) shelf(low, bass, 100, 0.7, at: 70),
    if (treble != 0) shelf(high, treble, 6000, 0.7, at: 8000),
    // Equalizador da música: picos de uma oitava em cada banda.
    for (final (i, g) in bands.indexed)
      if (g != 0 && i < eqBands.length)
        i == 0
            ? shelf(low, g, eqBands[i].round(), 0.8, at: 60)
            : i == eqBands.length - 1
            ? shelf(high, g, eqBands[i].round(), 0.8, at: 12000)
            : peak == null
            ? null
            : '$peak=f=${eqBands[i].round()}:t=o:w=1:g=${n(cap(g))}',
    if (night && has('acompressor'))
      'acompressor=threshold=0.08:ratio=4:attack=15:release=200:makeup=2.5',
    if (loud && has('dynaudnorm')) 'dynaudnorm=f=300:g=15:p=0.9:m=8',
  ].whereType<String>().toList();
  if (chain.isEmpty) return '';
  // No fim, um limitador: o reforço dos graves nunca "rebenta" (distorção).
  if (limiter) {
    chain.add('alimiter=limit=0.97:attack=5:release=50:level=disabled');
  }
  return 'lavfi=[${chain.join(',')}]';
}

/// Lê a lista "Available libavfilter filters" que o mpv escreve com af=help.
Set<String> parseFilterHelp(Iterable<String> lines) {
  final names = <String>{};
  for (final line in lines) {
    final m = RegExp(r'^\s*([a-z0-9_-]+)\s{2,}\S').firstMatch(line);
    if (m != null) names.add(m.group(1)!);
  }
  return names;
}

/// Erro do mpv quando um filtro de som não existe ou falha.
bool isAudioFilterError(String message) =>
    message.toLowerCase().contains('audio filter');

/// Propriedades de som aplicadas a todos os leitores.
Map<String, String> soundProperties(
  String filter, {
  bool music = false,
  bool normalize = false,
  bool exclusive = false,
  double headroom = 0,
}) => {
  // Filmes 5.1/7.1 em colunas/auscultadores de 2 canais: o mpv deita fora
  // o canal dos graves (LFE) ao misturar. Aqui entra na mistura. A troca de
  // frequência (ex.: 44,1 → 48 kHz) usa o filtro mais fino.
  'audio-swresample-o': 'lfe_mix_level=1,filter_size=64,phase_shift=12',
  'af': filter,
  // Sem limitador, baixa um pouco o volume para o reforço não distorcer.
  'volume-gain': headroom.toStringAsFixed(1),
  if (music) ...{
    // Volume igual entre faixas e álbuns (etiquetas ReplayGain).
    'replaygain': normalize ? 'album' : 'no',
    'replaygain-clip': 'no',
    // PC: som direto à placa, sem o misturador do Windows.
    'audio-exclusive': exclusive ? 'yes' : 'no',
  },
};

/// Ajustes de som da app (Definições > Som e ecrã "A tocar"). Mudar aqui
/// muda logo em todos os leitores abertos.
class AudioPrefs extends ChangeNotifier {
  AudioPrefs({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'global_iptv_sound_v1';

  SoundPreset preset = SoundPreset.enhanced;
  double bass = SoundPreset.enhanced.bassGain;
  double treble = SoundPreset.enhanced.trebleGain;
  bool loud = false;
  bool night = false;
  Future<void>? _loading;

  final _players = <NativePlayer>{};
  final _music = <NativePlayer>{};
  final _guards = <NativePlayer, StreamSubscription<String>>{};

  /// Leitor de música: equalizador, volume igual entre faixas, exclusivo.
  MusicEq musicEq = MusicEq.off;
  List<double> bands = List.of(MusicEq.off.gains);
  bool normalize = true;
  bool exclusive = false;

  /// Filtros que o mpv deste aparelho tem (null = ainda não se sabe).
  Set<String>? available;

  /// Os filtros falharam num leitor: o som fica sem efeitos até reiniciar.
  bool broken = false;
  Future<void>? _probing;

  /// Este aparelho consegue reforçar graves/agudos e equalizar?
  bool get supported =>
      !broken &&
      available != null &&
      (available!.contains('bass') ||
          available!.contains('lowshelf') ||
          available!.contains('equalizer'));

  Set<String>? get _usable => broken ? const {} : available;

  String get filter => soundFilter(
    bass: bass,
    treble: treble,
    loud: loud,
    night: night,
    available: _usable,
  );

  String get musicFilter => soundFilter(
    bass: bass,
    treble: treble,
    loud: loud,
    night: night,
    bands: musicEq == MusicEq.off ? const [] : bands,
    available: _usable,
  );

  double _headroom(String filter) {
    if (filter.isEmpty || filter.contains('alimiter')) return 0;
    final boost = [
      bass,
      treble,
      if (musicEq != MusicEq.off) ...bands,
    ].fold<double>(0, (a, b) => b > a ? b : a);
    return -(boost / 2).clamp(0, 6).toDouble();
  }

  /// Pergunta ao mpv que filtros tem (af=help). Uma vez por arranque.
  Future<void> probe() => _probing ??= () async {
    Player? player;
    try {
      player = Player(
        configuration: const PlayerConfiguration(logLevel: MPVLogLevel.info),
      );
      final lines = <String>[];
      final done = Completer<void>();
      var inList = false;
      final sub = player.stream.log.listen((l) {
        final text = l.text.trim();
        if (text.startsWith('Available libavfilter filters')) {
          inList = true;
        } else if (text.startsWith('If libavfilter filters clash')) {
          if (!done.isCompleted) done.complete();
        } else if (inList) {
          lines.add(text);
        }
      });
      final native = player.platform;
      if (native is NativePlayer) {
        await native.setProperty('vo', 'null');
        await native.setProperty('ao', 'null');
        try {
          await native.setProperty('af', 'help');
        } catch (_) {}
        await done.future.timeout(const Duration(seconds: 3), onTimeout: () {});
      }
      await sub.cancel();
      available = parseFilterHelp(lines);
    } catch (_) {
      available = const {};
    } finally {
      try {
        await player?.dispose();
      } catch (_) {}
    }
    notifyListeners();
  }();

  void chooseEq(MusicEq eq) {
    musicEq = eq;
    if (eq != MusicEq.custom) bands = List.of(eq.gains);
    _changed();
  }

  void setBand(int i, double gain) {
    if (i < 0 || i >= bands.length) return;
    bands = [...bands]..[i] = gain.clamp(-12, 12).toDouble();
    musicEq = MusicEq.custom;
    _changed();
  }

  void setMusic({bool? normalize, bool? exclusive}) {
    this.normalize = normalize ?? this.normalize;
    this.exclusive = exclusive ?? this.exclusive;
    _changed();
  }

  Future<void> load() => _loading ??= () async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return;
      final data = jsonDecode(raw);
      if (data is! Map) return;
      preset =
          SoundPreset.values
              .where((p) => p.name == data['preset'])
              .firstOrNull ??
          SoundPreset.enhanced;
      bass = (data['bass'] as num?)?.toDouble() ?? preset.bassGain;
      treble = (data['treble'] as num?)?.toDouble() ?? preset.trebleGain;
      loud = data['loud'] == true;
      night = data['night'] == true;
      musicEq =
          MusicEq.values.where((e) => e.name == data['eq']).firstOrNull ??
          MusicEq.off;
      final b = data['bands'];
      if (b is List && b.length == eqBands.length) {
        bands = [for (final v in b) (v as num).toDouble()];
      } else {
        bands = List.of(musicEq.gains);
      }
      normalize = data['normalize'] != false;
      exclusive = data['exclusive'] == true;
      _changed();
    } catch (_) {}
  }();

  void choose(SoundPreset p) {
    preset = p;
    if (p != SoundPreset.custom) {
      bass = p.bassGain;
      treble = p.trebleGain;
      loud = p.levels;
      night = p.compress;
    }
    _changed();
  }

  void set({double? bass, double? treble, bool? loud, bool? night}) {
    this.bass = (bass ?? this.bass).clamp(-6, 12).toDouble();
    this.treble = (treble ?? this.treble).clamp(-6, 8).toDouble();
    this.loud = loud ?? this.loud;
    this.night = night ?? this.night;
    preset = SoundPreset.custom;
    _changed();
  }

  void _changed() {
    notifyListeners();
    for (final p in [..._players]) {
      unawaited(_apply(p));
    }
    unawaited(_save());
  }

  Future<void> _save() async {
    try {
      await _storage.write(
        key: _key,
        value: jsonEncode({
          'preset': preset.name,
          'bass': bass,
          'treble': treble,
          'loud': loud,
          'night': night,
          'eq': musicEq.name,
          'bands': bands,
          'normalize': normalize,
          'exclusive': exclusive,
        }),
      );
    } catch (_) {}
  }

  /// Liga um leitor: recebe já os ajustes e as mudanças seguintes.
  Future<void> attach(Player player, {bool music = false}) async {
    final native = player.platform;
    if (native is! NativePlayer) return;
    _players.add(native);
    if (music) _music.add(native);
    // Rede de segurança: se um filtro falhar, tira-os logo (o leitor volta
    // a ligar sozinho e já sem filtros).
    _guards[native] ??= player.stream.error.listen((message) {
      if (!isAudioFilterError(message) || broken) return;
      broken = true;
      notifyListeners();
      for (final p in [..._players]) {
        unawaited(_apply(p));
      }
    });
    await _apply(native);
  }

  void detach(Player player) {
    final native = player.platform;
    if (native is NativePlayer) {
      _players.remove(native);
      _music.remove(native);
      unawaited(_guards.remove(native)?.cancel());
    }
  }

  Future<void> _apply(NativePlayer p) async {
    if (available == null) {
      await probe().timeout(const Duration(seconds: 4), onTimeout: () {});
      // Sem resposta do mpv: sem filtros (seguro).
      available ??= const {};
    }
    final music = _music.contains(p);
    final chosen = music ? musicFilter : filter;
    final props = soundProperties(
      chosen,
      music: music,
      normalize: normalize,
      exclusive: exclusive && Platform.isWindows,
      headroom: _headroom(chosen),
    );
    for (final e in props.entries) {
      try {
        await p.setProperty(e.key, e.value);
      } on AssertionError {
        // Leitor já fechado.
        _players.remove(p);
        _music.remove(p);
        unawaited(_guards.remove(p)?.cancel());
        return;
      } catch (_) {
        // Propriedade que este mpv não conhece: segue com as outras.
      }
    }
  }
}

final audioPrefs = AudioPrefs();
