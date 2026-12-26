// Modo noite: menos luz azul e menos brilho para ver TV às escuras.
// Igual à app Samsung: automático das 19h às 7h, ou sempre / nunca.
import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../tv/brand.dart';

enum NightSetting { auto, on, off }

/// Das 19h às 7h (hora do aparelho).
bool isNightHour(DateTime t) => t.hour >= 19 || t.hour < 7;

bool nightFor(NightSetting setting, DateTime now) => switch (setting) {
  NightSetting.on => true,
  NightSetting.off => false,
  NightSetting.auto => isNightHour(now),
};

class NightMode extends ChangeNotifier {
  NightMode({FlutterSecureStorage? storage, DateTime Function()? clock})
    : _storage = storage ?? const FlutterSecureStorage(),
      _clock = clock ?? DateTime.now;

  static const _key = 'global_iptv_night_v1';
  final FlutterSecureStorage _storage;
  final DateTime Function() _clock;
  Timer? _timer;

  NightSetting setting = NightSetting.auto;
  bool get active => Brand.night;

  /// Lê a escolha e verifica a hora a cada minuto.
  Future<void> load() async {
    final raw = await _storage.read(key: _key);
    setting = NightSetting.values.firstWhere(
      (s) => s.name == raw,
      orElse: () => NightSetting.auto,
    );
    evaluate();
    _timer ??= Timer.periodic(const Duration(minutes: 1), (_) => evaluate());
  }

  void evaluate() {
    final on = nightFor(setting, _clock());
    if (on == Brand.night) return;
    Brand.night = on;
    notifyListeners();
  }

  Future<void> choose(NightSetting value) async {
    setting = value;
    await _storage.write(key: _key, value: value.name);
    evaluate();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final nightMode = NightMode();
