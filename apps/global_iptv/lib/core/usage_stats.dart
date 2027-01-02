import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'profile_scope.dart';

/// Endereço do serviço de estatísticas do operador. Vazio (por omissão)
/// = nada é recolhido nem enviado.
const usageStatsUrl = String.fromEnvironment('GLOBAL_STATS_URL');

/// Estatísticas anónimas do dia: minutos por canal (só o nome), erros de
/// reprodução e tempo de troca de canal. Sem conta, endereço, IP guardado
/// nem identificador do aparelho. Nada em modo anónimo.
class UsageStats {
  UsageStats({
    FlutterSecureStorage? storage,
    HttpClient Function()? client,
    this.url = usageStatsUrl,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _client = client ?? HttpClient.new;

  static const _dataKey = 'global_iptv_stats_v1';
  static const _optKey = 'global_iptv_stats_opt_v1';
  static const maxChannels = 50;

  final FlutterSecureStorage _storage;
  final HttpClient Function() _client;
  final String url;

  bool enabled = true;
  String day = '';
  Map<String, int> minutes = {};
  int liveErrors = 0, vodErrors = 0;
  List<int> zapMs = [];
  bool _loaded = false;

  bool get active => url.isNotEmpty && enabled && !privateMode;

  static String dayOf(DateTime t) =>
      t.toUtc().toIso8601String().substring(0, 10);

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      enabled = await _storage.read(key: _optKey) != 'off';
      final raw = await _storage.read(key: _dataKey);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map;
      day = j['day'] as String? ?? '';
      minutes = {
        for (final e in (j['min'] as Map? ?? {}).entries)
          if (e.value is int) '${e.key}': e.value as int,
      };
      liveErrors = j['le'] as int? ?? 0;
      vodErrors = j['ve'] as int? ?? 0;
      zapMs = [
        for (final z in (j['zap'] as List? ?? const []))
          if (z is int) z,
      ];
    } catch (_) {}
  }

  Future<void> setEnabled(bool on) async {
    enabled = on;
    if (!on) _clear();
    try {
      await _storage.write(key: _optKey, value: on ? 'on' : 'off');
      if (!on) await _storage.delete(key: _dataKey);
    } catch (_) {}
  }

  void _clear() {
    minutes = {};
    liveErrors = 0;
    vodErrors = 0;
    zapMs = [];
  }

  /// Muda de dia: o que havia vai no próximo envio.
  Map<String, Object?>? _rollover(DateTime now) {
    final today = dayOf(now);
    if (day == today) return null;
    final previous = day.isEmpty ? null : report();
    day = today;
    _clear();
    return previous;
  }

  void watched(String channel, Duration time, {DateTime? now}) {
    if (!active || time < const Duration(minutes: 1)) return;
    _rollover(now ?? DateTime.now());
    final name = channel.trim();
    if (name.isEmpty) return;
    if (!minutes.containsKey(name) && minutes.length >= maxChannels) return;
    minutes[name] = (minutes[name] ?? 0) + time.inMinutes;
    unawaited(_save());
  }

  void error({required bool live, DateTime? now}) {
    if (!active) return;
    _rollover(now ?? DateTime.now());
    if (live) {
      liveErrors++;
    } else {
      vodErrors++;
    }
    unawaited(_save());
  }

  void zap(Duration time, {DateTime? now}) {
    if (!active) return;
    _rollover(now ?? DateTime.now());
    if (zapMs.length < 500) zapMs.add(time.inMilliseconds);
    unawaited(_save());
  }

  /// O que se envia: só agregados, sem nada que identifique o aparelho.
  Map<String, Object?> report() {
    final sorted = [...zapMs]..sort();
    return {
      'day': day,
      'platform': Platform.operatingSystem,
      'minutes': minutes,
      'errors': {'live': liveErrors, 'vod': vodErrors},
      if (sorted.isNotEmpty) 'zapMedianMs': sorted[sorted.length ~/ 2],
      if (sorted.isNotEmpty) 'zapCount': sorted.length,
    };
  }

  Future<void> _save() async {
    try {
      await _storage.write(
        key: _dataKey,
        value: jsonEncode({
          'day': day,
          'min': minutes,
          'le': liveErrors,
          've': vodErrors,
          'zap': zapMs,
        }),
      );
    } catch (_) {}
  }

  /// Ao abrir: envia o dia anterior (se houver) e começa o de hoje.
  Future<void> sendPending({String version = '', DateTime? now}) async {
    await load();
    if (!active) return;
    final previous = _rollover(now ?? DateTime.now());
    await _save();
    if (previous == null) return;
    final client = _client()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.postUrl(Uri.parse(url));
      request.headers
        ..contentType = ContentType.json
        ..set(HttpHeaders.userAgentHeader, 'GlobalIPTV-app');
      request.write(jsonEncode({...previous, 'version': version}));
      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      await response.drain<void>();
    } catch (_) {
      // Sem internet: esse dia perde-se (não acumula envios antigos).
    } finally {
      client.close(force: true);
    }
  }
}

final usageStats = UsageStats();
