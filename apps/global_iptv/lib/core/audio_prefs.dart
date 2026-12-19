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
}) {
  String n(double v) => v.toStringAsFixed(1);
  final chain = <String>[
    // Graves: prateleira abaixo dos ~100 Hz (bombo, baixo, explosões).
    if (bass != 0) 'bass=g=${n(bass)}:f=100:w=0.7',
    if (treble != 0) 'treble=g=${n(treble)}:f=6000:w=0.7',
    // Equalizador da música: picos de uma oitava em cada banda.
    for (final (i, g) in bands.indexed)
      if (g != 0 && i < eqBands.length)
        i == 0
            ? 'bass=g=${n(g)}:f=${eqBands[i].toStringAsFixed(0)}:w=0.8'
            : i == eqBands.length - 1
            ? 'treble=g=${n(g)}:f=${eqBands[i].toStringAsFixed(0)}:w=0.8'
            : 'equalizer=f=${eqBands[i].toStringAsFixed(0)}:t=o:w=1:g=${n(g)}',
    if (night)
      'acompressor=threshold=0.08:ratio=4:attack=15:release=200:makeup=2.5',
    if (loud) 'dynaudnorm=f=300:g=15:p=0.9:m=8',
  ];
  if (chain.isEmpty) return '';
  // No fim, um limitador: o reforço dos graves nunca "rebenta" (distorção).
  chain.add('alimiter=limit=0.97:attack=5:release=50:level=disabled');
  return 'lavfi=[${chain.join(',')}]';
}

/// Propriedades de som aplicadas a todos os leitores.
Map<String, String> soundProperties(
  String filter, {
  bool music = false,
  bool normalize = false,
  bool exclusive = false,
}) => {
  // Filmes 5.1/7.1 em colunas/auscultadores de 2 canais: o mpv deita fora
  // o canal dos graves (LFE) ao misturar. Aqui entra na mistura. A troca de
  // frequência (ex.: 44,1 → 48 kHz) usa o filtro mais fino.
  'audio-swresample-o': 'lfe_mix_level=1,filter_size=64,phase_shift=12',
  'af': filter,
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

  /// Leitor de música: equalizador, volume igual entre faixas, exclusivo.
  MusicEq musicEq = MusicEq.off;
  List<double> bands = List.of(MusicEq.off.gains);
  bool normalize = true;
  bool exclusive = false;

  String get filter =>
      soundFilter(bass: bass, treble: treble, loud: loud, night: night);

  String get musicFilter => soundFilter(
    bass: bass,
    treble: treble,
    loud: loud,
    night: night,
    bands: musicEq == MusicEq.off ? const [] : bands,
  );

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
    await _apply(native);
  }

  void detach(Player player) {
    final native = player.platform;
    if (native is NativePlayer) {
      _players.remove(native);
      _music.remove(native);
    }
  }

  Future<void> _apply(NativePlayer p) async {
    final music = _music.contains(p);
    final props = soundProperties(
      music ? musicFilter : filter,
      music: music,
      normalize: normalize,
      exclusive: exclusive && Platform.isWindows,
    );
    for (final e in props.entries) {
      try {
        await p.setProperty(e.key, e.value);
      } on AssertionError {
        // Leitor já fechado.
        _players.remove(p);
        _music.remove(p);
        return;
      } catch (_) {
        // Propriedade que este mpv não conhece: segue com as outras.
      }
    }
  }
}

final audioPrefs = AudioPrefs();
