import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'channel_library.dart' show channelKey;
import 'm3u.dart';
import 'profile_scope.dart';
import 'watch_progress.dart' show vodKey;

/// Faixa escolhida (áudio ou legenda), reconhecida noutra sessão pelo
/// idioma e nome; a posição só serve de desempate.
class TrackChoice {
  const TrackChoice({this.language, this.title, this.index = 0});
  final String? language, title;
  final int index;

  Map<String, Object?> toJson() => {
    if (language != null) 'lang': language,
    if (title != null) 'title': title,
    'i': index,
  };

  static TrackChoice? fromJson(Object? data) => data is Map
      ? TrackChoice(
          language: data['lang'] is String ? data['lang'] as String : null,
          title: data['title'] is String ? data['title'] as String : null,
          index: data['i'] is int ? data['i'] as int : 0,
        )
      : null;
}

String _norm(String? s) => (s ?? '').trim().toLowerCase();

/// Posição da faixa que corresponde a [choice] em [tracks] (idioma, nome),
/// ou null se não houver nenhuma parecida.
int? matchTrack(List<(String?, String?)> tracks, TrackChoice choice) {
  final lang = _norm(choice.language), title = _norm(choice.title);
  int? sameLang;
  for (var i = 0; i < tracks.length; i++) {
    final (tLang, tTitle) = tracks[i];
    final l = _norm(tLang), t = _norm(tTitle);
    if (l == lang && t == title && (l.isNotEmpty || t.isNotEmpty)) return i;
    if (lang.isNotEmpty && l == lang) {
      // Vários com o mesmo idioma: prefere a mesma posição.
      if (sameLang == null || i == choice.index) sameLang = i;
    }
  }
  if (sameLang != null) return sameLang;
  if (lang.isEmpty && title.isEmpty && choice.index < tracks.length) {
    return choice.index;
  }
  return null;
}

/// Como estava cada filme, episódio ou canal: faixa de áudio, legenda
/// (interna, externa ou desligada) e atraso da legenda.
class TitlePrefs {
  const TitlePrefs({
    this.audio,
    this.subtitle,
    this.subtitlesOff = false,
    this.externalFile,
    this.externalLabel,
    this.subDelay = 0,
    this.updated = 0,
  });

  final TrackChoice? audio, subtitle;
  final bool subtitlesOff;

  /// Legenda externa (ficheiro/online/traduzida) guardada em disco.
  final String? externalFile, externalLabel;
  final double subDelay;
  final int updated;

  TitlePrefs copyWith({
    TrackChoice? audio,
    TrackChoice? subtitle,
    bool clearSubtitle = false,
    bool? subtitlesOff,
    String? externalFile,
    String? externalLabel,
    bool clearExternal = false,
    double? subDelay,
  }) => TitlePrefs(
    audio: audio ?? this.audio,
    subtitle: clearSubtitle ? null : subtitle ?? this.subtitle,
    subtitlesOff: subtitlesOff ?? this.subtitlesOff,
    externalFile: clearExternal ? null : externalFile ?? this.externalFile,
    externalLabel: clearExternal ? null : externalLabel ?? this.externalLabel,
    subDelay: subDelay ?? this.subDelay,
    updated: DateTime.now().millisecondsSinceEpoch,
  );

  Map<String, Object?> toJson() => {
    if (audio != null) 'a': audio!.toJson(),
    if (subtitle != null) 's': subtitle!.toJson(),
    if (subtitlesOff) 'off': true,
    if (externalFile != null) 'xf': externalFile,
    if (externalLabel != null) 'xl': externalLabel,
    if (subDelay != 0) 'd': subDelay,
    'at': updated,
  };

  static TitlePrefs fromJson(Map data) => TitlePrefs(
    audio: TrackChoice.fromJson(data['a']),
    subtitle: TrackChoice.fromJson(data['s']),
    subtitlesOff: data['off'] == true,
    externalFile: data['xf'] is String ? data['xf'] as String : null,
    externalLabel: data['xl'] is String ? data['xl'] as String : null,
    subDelay: data['d'] is num ? (data['d'] as num).toDouble() : 0,
    updated: data['at'] is int ? data['at'] as int : 0,
  );
}

/// Preferências de reprodução por perfil: por título e, para títulos
/// novos, o último idioma de áudio/legenda escolhido.
class PlaybackPrefs {
  PlaybackPrefs({FlutterSecureStorage? storage, Directory? subtitlesDir})
    : _storage = storage ?? const FlutterSecureStorage(),
      _subsDir = subtitlesDir;
  final FlutterSecureStorage _storage;
  final Directory? _subsDir;
  static const _key = 'global_iptv_playback_v1';
  static const maxTitles = 300;

  final _titles = <String, TitlePrefs>{};
  String? audioLanguage, subtitleLanguage;
  bool subtitlesOffByDefault = false;

  /// Último volume (0–100), igual para tudo.
  double? volume;
  Future<void>? _loading;

  Future<void> load() => _loading ??= _read();

  void reset() {
    _titles.clear();
    audioLanguage = subtitleLanguage = null;
    subtitlesOffByDefault = false;
    volume = null;
    _loading = null;
  }

  /// Chave sem palavra-passe (a mesma do "Continuar a ver" e dos canais).
  static String keyFor(PlaylistEntry entry, {required bool live}) =>
      live ? channelKey(entry) : vodKey(entry);

  TitlePrefs? forTitle(PlaylistEntry entry, {required bool live}) =>
      _titles[keyFor(entry, live: live)];

  Future<void> _read() async {
    try {
      final raw = await _storage.read(key: scopedKey(_key));
      final data = raw == null ? null : jsonDecode(raw);
      if (data is! Map) return;
      final titles = data['t'];
      if (titles is Map) {
        for (final e in titles.entries) {
          if (e.key is String && e.value is Map) {
            _titles[e.key as String] = TitlePrefs.fromJson(e.value as Map);
          }
        }
      }
      audioLanguage = data['al'] is String ? data['al'] as String : null;
      subtitleLanguage = data['sl'] is String ? data['sl'] as String : null;
      subtitlesOffByDefault = data['off'] == true;
      volume = data['v'] is num ? (data['v'] as num).toDouble() : null;
    } catch (_) {
      // Dados ilegíveis: começa vazio.
    }
  }

  Future<void> _save() async {
    if (_titles.length > maxTitles) {
      final ordered = _titles.entries.toList()
        ..sort((a, b) => b.value.updated.compareTo(a.value.updated));
      for (final old in ordered.skip(maxTitles)) {
        _titles.remove(old.key);
        _deleteFile(old.value.externalFile);
      }
    }
    try {
      await _storage.write(
        key: scopedKey(_key),
        value: jsonEncode({
          't': {for (final e in _titles.entries) e.key: e.value.toJson()},
          if (audioLanguage != null) 'al': audioLanguage,
          if (subtitleLanguage != null) 'sl': subtitleLanguage,
          if (subtitlesOffByDefault) 'off': true,
          if (volume != null) 'v': volume,
        }),
      );
    } catch (_) {
      // Sem armazenamento: fica só nesta sessão.
    }
  }

  Future<void> _update(
    PlaylistEntry entry,
    bool live,
    TitlePrefs Function(TitlePrefs) change,
  ) async {
    if (isPrivateUrl(entry.url)) return;
    await load();
    final key = keyFor(entry, live: live);
    _titles[key] = change(_titles[key] ?? const TitlePrefs());
    await _save();
  }

  Future<void> setAudio(
    PlaylistEntry entry,
    TrackChoice choice, {
    required bool live,
  }) {
    if (_norm(choice.language).isNotEmpty) audioLanguage = choice.language;
    return _update(entry, live, (p) => p.copyWith(audio: choice));
  }

  /// [choice] null = legendas desligadas.
  Future<void> setSubtitle(
    PlaylistEntry entry,
    TrackChoice? choice, {
    required bool live,
  }) {
    subtitlesOffByDefault = choice == null;
    if (choice != null && _norm(choice.language).isNotEmpty) {
      subtitleLanguage = choice.language;
    }
    return _update(
      entry,
      live,
      (p) => choice == null
          ? p.copyWith(
              subtitlesOff: true,
              clearSubtitle: true,
              clearExternal: true,
            )
          : p.copyWith(
              subtitle: choice,
              subtitlesOff: false,
              clearExternal: true,
            ),
    );
  }

  Future<void> setVolume(double value) async {
    await load();
    volume = value.clamp(0, 100).toDouble();
    await _save();
  }

  Future<void> setSubDelay(
    PlaylistEntry entry,
    double seconds, {
    required bool live,
  }) => _update(entry, live, (p) => p.copyWith(subDelay: seconds));

  Directory get _dir =>
      _subsDir ??
      Directory(
        '${Directory.systemTemp.path}${Platform.pathSeparator}'
        'global_iptv_subs',
      );

  /// Guarda a legenda externa (texto SRT) para voltar a carregá-la.
  Future<void> setExternal(
    PlaylistEntry entry,
    String srt,
    String label, {
    required bool live,
  }) async {
    if (isPrivateUrl(entry.url)) return;
    final key = keyFor(entry, live: live);
    final name =
        '${key.hashCode.toUnsigned(32).toRadixString(16)}'
        '-${activeProfileId.hashCode.toUnsigned(32).toRadixString(16)}.srt';
    try {
      await _dir.create(recursive: true);
      await File(
        '${_dir.path}${Platform.pathSeparator}$name',
      ).writeAsString(srt);
    } catch (_) {
      return;
    }
    subtitlesOffByDefault = false;
    await _update(
      entry,
      live,
      (p) => p.copyWith(
        externalFile: name,
        externalLabel: label,
        subtitlesOff: false,
        clearSubtitle: true,
      ),
    );
  }

  /// Texto da legenda externa guardada, se ainda existir.
  Future<String?> externalText(TitlePrefs prefs) async {
    final name = prefs.externalFile;
    if (name == null) return null;
    try {
      return await File(
        '${_dir.path}${Platform.pathSeparator}$name',
      ).readAsString();
    } catch (_) {
      return null;
    }
  }

  void _deleteFile(String? name) {
    if (name == null) return;
    try {
      File('${_dir.path}${Platform.pathSeparator}$name').deleteSync();
    } catch (_) {}
  }

  /// Apaga tudo do perfil ativo (Definições > Privacidade).
  Future<void> clearAll() async {
    await load();
    for (final p in _titles.values) {
      _deleteFile(p.externalFile);
    }
    reset();
    _loading = Future.value();
    try {
      await _storage.delete(key: scopedKey(_key));
    } catch (_) {}
  }
}

/// Preferências partilhadas pela app.
final playbackPrefs = PlaybackPrefs();
