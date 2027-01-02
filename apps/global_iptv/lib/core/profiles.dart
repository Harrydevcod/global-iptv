import 'listen_history.dart';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'channel_library.dart';
import 'audio_session.dart';
import 'profile_scope.dart';
import 'radio.dart';
import 'podcasts.dart';
import 'watch_progress.dart';
import 'playback_prefs.dart';
import '../l10n/strings.dart';
import 'recommend.dart';

/// Cores dos perfis (índice guardado).
const profileColors = [
  0xff5c91d6, // azul
  0xffd08543, // laranja
  0xff2ea5b8, // ciano
  0xff2bab6b, // verde
  0xffd65c7a, // rosa
  0xffb4922d, // âmbar
];

class Profile {
  const Profile({
    required this.id,
    required this.name,
    this.color = 0,
    this.kids = false,
  });
  final String id;
  final String name;
  final int color;

  /// Perfil Crianças: só categorias infantis, sem adultos.
  final bool kids;

  int get colorValue => profileColors[color % profileColors.length];

  Profile copyWith({String? name, int? color, bool? kids}) => Profile(
    id: id,
    name: name ?? this.name,
    color: color ?? this.color,
    kids: kids ?? this.kids,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'color': color,
    'kids': kids,
  };

  static Profile? fromJson(Object? v) {
    if (v is! Map) return null;
    final id = v['id'], name = v['name'];
    if (id is! String || name is! String || id.isEmpty) return null;
    return Profile(
      id: id,
      name: name,
      color: v['color'] is int ? v['color'] as int : 0,
      kids: v['kids'] == true,
    );
  }
}

/// Perfis da família. Cada perfil tem favoritos, recentes e "Continuar a
/// ver" próprios (chaves com o id do perfil).
class ProfileStore {
  ProfileStore({
    FlutterSecureStorage? storage,
    ChannelLibrary? library,
    WatchProgress? progress,
    AudioSession? audio,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _library = library,
       _progress = progress,
       _audio = audio;
  static const _key = 'global_iptv_profiles_v1';
  static const maxProfiles = 6;
  final FlutterSecureStorage _storage;
  final ChannelLibrary? _library;
  final WatchProgress? _progress;
  final AudioSession? _audio;
  ChannelLibrary get library => _library ?? channelLibrary;
  WatchProgress get progress => _progress ?? watchProgress;

  List<Profile> _profiles = const [Profile(id: 'default', name: 'Principal')];
  String _active = 'default';
  bool _chosen = false;
  Future<void>? _loading;

  List<Profile> get profiles => List.unmodifiable(_profiles);
  Profile get active =>
      _profiles.firstWhere((p) => p.id == _active, orElse: () => _profiles[0]);

  /// Mostrar "Quem está a ver?" ao abrir: há mais de um perfil e ainda não
  /// se escolheu nesta sessão.
  bool get shouldAsk => _profiles.length > 1 && !_chosen;

  Future<void> load() => _loading ??= () async {
    try {
      final raw = await _storage.read(key: _key);
      final data = raw == null ? null : jsonDecode(raw);
      if (data is Map) {
        final list = [
          for (final p in (data['profiles'] as List? ?? const []))
            ?Profile.fromJson(p),
        ];
        if (list.isNotEmpty) {
          if (!list.any((p) => p.id == 'default')) {
            list.insert(0, const Profile(id: 'default', name: 'Principal'));
          }
          _profiles = list;
        }
        final last = data['active'];
        if (last is String && _profiles.any((p) => p.id == last)) {
          _active = last;
        }
      }
    } catch (_) {
      // Dados ilegíveis: só o perfil principal.
    }
    _apply();
  }();

  void _apply() {
    activeProfileId = active.id;
    kidsProfileActive = active.kids;
  }

  Future<void> _save() async {
    try {
      await _storage.write(
        key: _key,
        value: jsonEncode({
          'active': _active,
          'profiles': [for (final p in _profiles) p.toJson()],
        }),
      );
    } catch (_) {
      // Sem armazenamento: vale só nesta sessão.
    }
  }

  /// Muda de perfil e recarrega favoritos, recentes e "Continuar a ver".
  Future<void> select(String id) async {
    await load();
    if (!_profiles.any((p) => p.id == id)) return;
    _chosen = true;
    if (id != _active) {
      final audio = _audio ?? audioSession;
      if (audio.current?.restricted == true) await audio.stop();
      _active = id;
      _apply();
      if (kidsProfileActive &&
          (audio.current?.live == true || audio.current?.restricted == true)) {
        await audio.stop();
      }
      library.reset();
      progress.reset();
      playbackPrefs.reset();
      await _save();
    }
    await Future.wait([library.load(), progress.load()]);
  }

  Future<Profile> add(String name, {int? color, bool kids = false}) async {
    await load();
    if (_profiles.length >= maxProfiles) {
      throw StateError(tr('Máximo de {0} perfis.', [maxProfiles]));
    }
    final id =
        'p${DateTime.now().millisecondsSinceEpoch}${Random().nextInt(999)}';
    final profile = Profile(
      id: id,
      name: name.trim().isEmpty
          ? 'Perfil ${_profiles.length + 1}'
          : name.trim(),
      color: color ?? _profiles.length % profileColors.length,
      kids: kids,
    );
    _profiles = [..._profiles, profile];
    await _save();
    return profile;
  }

  Future<void> update(Profile profile) async {
    await load();
    _profiles = [for (final p in _profiles) p.id == profile.id ? profile : p];
    if (profile.id == _active) {
      _apply();
      final audio = _audio ?? audioSession;
      if (kidsProfileActive &&
          (audio.current?.live == true || audio.current?.restricted == true)) {
        await audio.stop();
      }
    }
    await _save();
  }

  /// Remove o perfil e os seus dados. O principal não se remove.
  Future<void> remove(String id) async {
    await load();
    if (id == 'default' || !_profiles.any((p) => p.id == id)) return;
    final wasActive = id == _active;
    // Apaga os dados com as chaves desse perfil.
    final previous = activeProfileId;
    activeProfileId = id;
    await Future.wait([
      library.wipe(),
      progress.wipe(),
      RadioStore(storage: _storage).wipe(),
      PodcastStore(storage: _storage).wipe(),
      WatchHistory(storage: _storage).clear(),
      ListenHistory(storage: _storage).clear(),
      _storage.delete(key: scopedKey('global_iptv_series_v1')),
    ]);
    activeProfileId = previous;
    _profiles = [
      for (final p in _profiles)
        if (p.id != id) p,
    ];
    if (wasActive) {
      _active = 'default';
      _apply();
    }
    library.reset();
    progress.reset();
    playbackPrefs.reset();
    await _save();
    await Future.wait([library.load(), progress.load()]);
  }
}

final profileStore = ProfileStore();
