import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'profile_scope.dart';

/// Como a app abre. "Abrir no último canal" faz a app comportar-se como uma
/// box de operador: liga logo no canal que estava a ver. Por perfil.
class StartPrefs {
  StartPrefs({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'global_iptv_open_last_v1';
  final FlutterSecureStorage _storage;
  bool openLastChannel = false;
  String? _scope;

  Future<void> load() async {
    final scope = scopedKey(_key);
    if (_scope == scope) return;
    _scope = scope;
    try {
      openLastChannel = await _storage.read(key: scope) == '1';
    } catch (_) {
      openLastChannel = false;
    }
  }

  Future<void> setOpenLastChannel(bool on) async {
    await load();
    openLastChannel = on;
    try {
      if (on) {
        await _storage.write(key: _scope!, value: '1');
      } else {
        await _storage.delete(key: _scope!);
      }
    } catch (_) {}
  }

  void reset() => _scope = null;
}

final startPrefs = StartPrefs();

/// Só abre direto no canal com um canal recente, fora do modo anónimo e
/// sem perfil Crianças (que não vê canais em direto sem escolher).
bool shouldOpenLastChannel({
  required bool enabled,
  required bool hasLastChannel,
}) => enabled && hasLastChannel && !privateMode && !kidsProfileActive;
