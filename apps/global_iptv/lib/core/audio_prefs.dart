import 'dart:async';
import 'dart:convert';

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

/// Filtros de áudio do mpv para estes ajustes (vazio = sem filtros).
String soundFilter({
  required double bass,
  required double treble,
  bool loud = false,
  bool night = false,
}) {
  String n(double v) => v.toStringAsFixed(1);
  final chain = <String>[
    // Graves: prateleira abaixo dos ~100 Hz (bombo, baixo, explosões).
    if (bass != 0) 'bass=g=${n(bass)}:f=100:w=0.7',
    if (treble != 0) 'treble=g=${n(treble)}:f=6000:w=0.7',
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
Map<String, String> soundProperties(String filter) => {
  // Filmes 5.1/7.1 em colunas/auscultadores de 2 canais: o mpv deita fora
  // o canal dos graves (LFE) ao misturar. Aqui entra na mistura.
  'audio-swresample-o': 'lfe_mix_level=1',
  'af': filter,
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

  String get filter =>
      soundFilter(bass: bass, treble: treble, loud: loud, night: night);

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
        }),
      );
    } catch (_) {}
  }

  /// Liga um leitor: recebe já os ajustes e as mudanças seguintes.
  Future<void> attach(Player player) async {
    final native = player.platform;
    if (native is! NativePlayer) return;
    _players.add(native);
    await _apply(native);
  }

  void detach(Player player) {
    final native = player.platform;
    if (native is NativePlayer) _players.remove(native);
  }

  Future<void> _apply(NativePlayer p) async {
    try {
      for (final e in soundProperties(filter).entries) {
        await p.setProperty(e.key, e.value);
      }
    } catch (_) {
      // Leitor já fechado.
      _players.remove(p);
    }
  }
}

final audioPrefs = AudioPrefs();
