import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'm3u.dart';
import 'profile_scope.dart';

/// Chave estável de um canal. Num URL Xtream (`/live/<user>/<pass>/<id>.ts`)
/// usa servidor + utilizador + `stream_id`, que não mudam quando o fornecedor
/// reorganiza a lista; assim os favoritos sobrevivem às atualizações.
String channelKey(PlaylistEntry channel) {
  final url = channel.url;
  final segments = url.pathSegments;
  final live = segments.lastIndexOf('live');
  if (live >= 0 && segments.length == live + 4) {
    final id = segments[live + 3].split('.').first;
    if (RegExp(r'^\d+$').hasMatch(id)) {
      return 'xt|${url.host}:${url.port}|${segments[live + 1]}|$id';
    }
  }
  return 'url|$url';
}

/// Favoritos, recentes e último canal do cliente, guardados no armazenamento
/// seguro (os URLs Xtream contêm credenciais).
class ChannelLibrary {
  ChannelLibrary({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'global_iptv_library_v1';
  static const maxRecents = 20;

  List<String> _favorites = [];
  List<PlaylistEntry> _recents = [];
  Map<String, String> _aspects = {};
  Map<String, int> _shifts = {};
  Set<String> _hiddenGroups = {};
  List<String> _pinnedGroups = [];
  bool _loaded = false;
  Future<void>? _loading;

  List<String> get favorites => List.unmodifiable(_favorites);
  List<PlaylistEntry> get recents => List.unmodifiable(_recents);
  PlaylistEntry? get lastChannel => _recents.firstOrNull;

  Future<void> load() => _loading ??= _read();

  /// Troca de perfil: esquece o que está em memória; o próximo [load] lê
  /// os dados do perfil ativo.
  void reset() {
    _favorites = [];
    _recents = [];
    _aspects = {};
    _shifts = {};
    _hiddenGroups = {};
    _pinnedGroups = [];
    _loaded = false;
    _loading = null;
  }

  /// Apaga os dados guardados do perfil ativo (ao remover o perfil).
  Future<void> wipe() async {
    reset();
    await _storage.delete(key: scopedKey(_key));
  }

  Future<void> _read() async {
    try {
      final raw = await _storage.read(key: scopedKey(_key));
      if (raw != null) {
        final data = jsonDecode(raw) as Map;
        _favorites = [
          for (final f in (data['favorites'] as List? ?? const []))
            if (f is String) f,
        ];
        _recents = [
          for (final r in (data['recents'] as List? ?? const []))
            ?_entryFromJson(r),
        ];
        final aspects = data['aspects'];
        if (aspects is Map) {
          _aspects = {
            for (final e in aspects.entries)
              if (e.key is String && e.value is String)
                e.key as String: e.value as String,
          };
        }
        final shifts = data['epg_shift'];
        if (shifts is Map) {
          _shifts = {
            for (final e in shifts.entries)
              if (e.key is String && e.value is int)
                e.key as String: e.value as int,
          };
        }
        _hiddenGroups = {
          for (final g in (data['hidden_groups'] as List? ?? const []))
            if (g is String) g,
        };
        _pinnedGroups = [
          for (final g in (data['pinned_groups'] as List? ?? const []))
            if (g is String) g,
        ];
      }
    } catch (_) {
      // Dados ilegíveis: começa vazio em vez de bloquear a app.
    }
    _loaded = true;
  }

  static PlaylistEntry? _entryFromJson(Object? value) {
    if (value is! Map) return null;
    final title = value['title'], url = Uri.tryParse('${value['url']}');
    if (title is! String || url == null || !url.hasScheme) return null;
    return PlaylistEntry(
      title: title,
      url: url,
      epgId: value['epg_id'] as String?,
      logo: value['logo'] is String ? value['logo'] as String : '',
    );
  }

  Future<void> _save() => _storage.write(
    key: scopedKey(_key),
    value: jsonEncode({
      'favorites': _favorites,
      'recents': [
        for (final r in _recents)
          {
            'title': r.title,
            'url': '${r.url}',
            'epg_id': ?r.epgId,
            if (r.logo.isNotEmpty) 'logo': r.logo,
          },
      ],
      'aspects': _aspects,
      'epg_shift': _shifts,
      'hidden_groups': _hiddenGroups.toList(),
      'pinned_groups': _pinnedGroups,
    }),
  );

  /// Grupos (categorias) ocultos e fixados no topo. A chave do grupo inclui
  /// a conta e o tipo: `<servidor|utilizador>|<tipo>|<category_id>`.
  bool isGroupHidden(String groupKey) => _hiddenGroups.contains(groupKey);

  /// Tira um canal de "Vistos recentemente".
  Future<void> removeRecent(PlaylistEntry channel) async {
    await load();
    final key = channelKey(channel);
    final before = _recents.length;
    _recents = [..._recents.where((r) => channelKey(r) != key)];
    if (_recents.length != before) await _save();
  }

  /// Apaga todos os "Vistos recentemente" do perfil ativo.
  Future<void> clearRecents() async {
    await load();
    if (_recents.isEmpty) return;
    _recents = [];
    await _save();
  }

  /// Posição entre os fixados, ou -1.
  int groupPinRank(String groupKey) => _pinnedGroups.indexOf(groupKey);

  Future<void> setGroupHidden(String groupKey, bool hidden) async {
    await load();
    if (hidden) {
      _hiddenGroups.add(groupKey);
      _pinnedGroups.remove(groupKey);
    } else {
      _hiddenGroups.remove(groupKey);
    }
    await _save();
  }

  Future<void> setGroupPinned(String groupKey, bool pinned) async {
    await load();
    _pinnedGroups.remove(groupKey);
    if (pinned) {
      _pinnedGroups.add(groupKey);
      _hiddenGroups.remove(groupKey);
    }
    await _save();
  }

  /// Sobe (-1) ou desce (+1) um grupo fixado.
  Future<void> movePinnedGroup(String groupKey, int step) async {
    await load();
    final i = _pinnedGroups.indexOf(groupKey);
    final j = i + step;
    if (i < 0 || j < 0 || j >= _pinnedGroups.length) return;
    _pinnedGroups[i] = _pinnedGroups[j];
    _pinnedGroups[j] = groupKey;
    await _save();
  }

  /// Acerto de fuso do guia deste canal, em minutos (0 = sem acerto).
  int epgShiftFor(PlaylistEntry channel) => _shifts[channelKey(channel)] ?? 0;

  Future<void> setEpgShift(PlaylistEntry channel, int minutes) async {
    await load();
    final key = channelKey(channel);
    if (minutes == 0) {
      _shifts.remove(key);
    } else {
      _shifts[key] = minutes;
    }
    await _save();
  }

  /// Proporção guardada para o canal (nome de [AspectMode]), ou null.
  String? aspectFor(PlaylistEntry channel) => _aspects[channelKey(channel)];

  /// Guarda a proporção do canal; null volta ao padrão (Ajustar).
  Future<void> setAspect(PlaylistEntry channel, String? mode) async {
    await load();
    final key = channelKey(channel);
    if (mode == null) {
      _aspects.remove(key);
    } else {
      _aspects[key] = mode;
    }
    await _save();
  }

  bool isFavorite(PlaylistEntry channel) =>
      _favorites.contains(channelKey(channel));

  /// Liga/desliga o favorito. Devolve o novo estado.
  Future<bool> toggleFavorite(PlaylistEntry channel) async {
    await load();
    final key = channelKey(channel);
    final added = !_favorites.remove(key);
    if (added) _favorites.add(key);
    await _save();
    return added;
  }

  /// Regista o canal como o mais recente (topo da lista, sem duplicados).
  Future<void> addRecent(PlaylistEntry channel) async {
    if (isPrivateUrl(channel.url)) return;
    await load();
    final key = channelKey(channel);
    _recents
      ..removeWhere((r) => channelKey(r) == key)
      ..insert(0, channel);
    if (_recents.length > maxRecents) {
      _recents = _recents.sublist(0, maxRecents);
    }
    await _save();
  }

  /// Posição do canal nos favoritos (para manter a ordem do cliente).
  int favoriteRank(PlaylistEntry channel) =>
      _favorites.indexOf(channelKey(channel));

  /// Posição do canal nos recentes, ou -1.
  int recentRank(PlaylistEntry channel) {
    final key = channelKey(channel);
    return _recents.indexWhere((r) => channelKey(r) == key);
  }

  bool get isLoaded => _loaded;
}

/// Biblioteca partilhada pela app.
final channelLibrary = ChannelLibrary();
