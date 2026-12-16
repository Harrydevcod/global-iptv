import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'activation_api.dart';

/// Guarda a sessão do operador e o identificador do dispositivo no
/// armazenamento seguro (Keystore no Android).
class SessionStore {
  SessionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _sessionKey = 'global_iptv_operator_session_v1';
  static const _deviceKey = 'global_iptv_device_id_v1';

  Future<OperatorSession?> read() async {
    final value = await _storage.read(key: _sessionKey);
    if (value == null) return null;
    try {
      return OperatorSession.fromJson(
        Map<String, dynamic>.from(jsonDecode(value) as Map),
      );
    } catch (_) {
      // Sessão corrompida: obriga a nova ativação em vez de bloquear a app.
      await clear();
      return null;
    }
  }

  Future<void> save(OperatorSession session) =>
      _storage.write(key: _sessionKey, value: jsonEncode(session.toJson()));

  Future<void> clear() => _storage.delete(key: _sessionKey);

  /// Identificador aleatório e estável deste dispositivo (não usa IMEI/MAC).
  Future<String> deviceId() async {
    final existing = await _storage.read(key: _deviceKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await _storage.write(key: _deviceKey, value: id);
    return id;
  }
}
