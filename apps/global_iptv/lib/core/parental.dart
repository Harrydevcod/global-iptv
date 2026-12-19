import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'search.dart';
import '../l10n/strings.dart';

/// Palavras que marcam um grupo como adulto (bloqueado por defeito).
const _adultWords = [
  'adult',
  'adulto',
  'adultos',
  'xxx',
  '18',
  'porn',
  'erotic',
];

bool looksAdult(String groupName) {
  final words = normalizeForSearch(groupName).split(' ');
  return words.any(_adultWords.contains);
}

/// Controlo parental: PIN de 4 dígitos e grupos bloqueados. O PIN fica no
/// armazenamento seguro do aparelho; depois de o introduzir, os grupos
/// ficam desbloqueados até a app fechar.
class ParentalControl {
  ParentalControl({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'global_iptv_parental_v1';

  String? _pin;
  Set<String> _locked = {}, _unlockedByUser = {};
  bool _sessionUnlocked = false;
  Future<void>? _loading;

  bool get hasPin => _pin != null;
  bool get sessionUnlocked => _sessionUnlocked;

  Future<void> load() =>
      _loading ??= _read().whenComplete(() => _loaded = true);

  /// true depois de [load] acabar (evita esperar de novo).
  bool get loaded => _loaded;
  bool _loaded = false;

  Future<void> _read() async {
    try {
      final raw = await _storage.read(key: _key);
      final data = raw == null ? null : jsonDecode(raw);
      if (data is! Map) return;
      final pin = data['pin'];
      if (pin is String && RegExp(r'^\d{4}$').hasMatch(pin)) _pin = pin;
      _locked = {
        for (final g in (data['locked'] as List? ?? const []))
          if (g is String) g,
      };
      _unlockedByUser = {
        for (final g in (data['allowed'] as List? ?? const []))
          if (g is String) g,
      };
    } catch (_) {
      // Ilegível: sem PIN (o cliente define outro).
    }
  }

  Future<void> _save() => _storage.write(
    key: _key,
    value: jsonEncode({
      'pin': ?_pin,
      'locked': _locked.toList(),
      'allowed': _unlockedByUser.toList(),
    }),
  );

  /// Grupo bloqueado: marcado pelo cliente, ou com nome adulto (a não ser
  /// que o cliente o tenha libertado). Só conta quando há PIN.
  bool isLocked(String groupKey, String groupName) {
    if (!hasPin) return false;
    if (_locked.contains(groupKey)) return true;
    return looksAdult(groupName) && !_unlockedByUser.contains(groupKey);
  }

  /// Esconder agora? (bloqueado e a sessão ainda não foi desbloqueada).
  bool hides(String groupKey, String groupName) =>
      !_sessionUnlocked && isLocked(groupKey, groupName);

  Future<void> setLocked(String groupKey, String groupName, bool locked) async {
    await load();
    if (locked) {
      _locked.add(groupKey);
      _unlockedByUser.remove(groupKey);
    } else {
      _locked.remove(groupKey);
      if (looksAdult(groupName)) _unlockedByUser.add(groupKey);
    }
    await _save();
  }

  bool check(String pin) => _pin != null && pin == _pin;

  /// Desbloqueia até a app fechar, se o PIN estiver certo.
  bool unlock(String pin) {
    if (!check(pin)) return false;
    _sessionUnlocked = true;
    return true;
  }

  void lockAgain() => _sessionUnlocked = false;

  Future<void> setPin(String pin) async {
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      throw ArgumentError(tr('O PIN tem 4 algarismos.'));
    }
    await load();
    _pin = pin;
    _sessionUnlocked = false;
    await _save();
  }

  /// Desliga o controlo parental (pede o PIN antes, na interface).
  Future<void> removePin() async {
    await load();
    _pin = null;
    _sessionUnlocked = false;
    await _save();
  }
}

/// Controlo parental partilhado pela app.
final parentalControl = ParentalControl();
