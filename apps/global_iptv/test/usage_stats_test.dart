import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/profile_scope.dart';
import 'package:global_iptv/core/usage_stats.dart';
import 'package:global_iptv/tv/zap_stats.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    privateMode = false;
  });
  final day1 = DateTime.utc(2026, 12, 23, 10);
  final day2 = DateTime.utc(2026, 12, 24, 10);

  test('sem endereço não recolhe nada', () async {
    final s = UsageStats(url: '');
    await s.load();
    s.watched('RTC', const Duration(minutes: 5), now: day1);
    expect(s.minutes, isEmpty);
  });

  test('junta minutos por canal, erros e zapping; só agregados', () async {
    final s = UsageStats(url: 'https://stats.example.invalid/api/stats');
    await s.load();
    s.watched('RTC', const Duration(minutes: 5), now: day1);
    s.watched('RTC', const Duration(minutes: 3), now: day1);
    s.watched('TCV', const Duration(seconds: 30), now: day1);
    s.error(live: true, now: day1);
    s.zap(const Duration(milliseconds: 900), now: day1);
    s.zap(const Duration(milliseconds: 1500), now: day1);
    final r = s.report();
    expect(r['minutes'], {'RTC': 8});
    expect(r['errors'], {'live': 1, 'vod': 0});
    expect(r['zapCount'], 2);
    expect(r.keys, isNot(contains('device')));
    // Dia novo começa do zero.
    s.watched('TCV', const Duration(minutes: 2), now: day2);
    expect(s.minutes, {'TCV': 2});
  });

  test('modo anónimo e opção desligada não recolhem', () async {
    final s = UsageStats(url: 'https://stats.example.invalid/api/stats');
    await s.load();
    privateMode = true;
    s.watched('RTC', const Duration(minutes: 5), now: day1);
    privateMode = false;
    await s.setEnabled(false);
    s.watched('RTC', const Duration(minutes: 5), now: day1);
    expect(s.minutes, isEmpty);
  });

  test('resumo do zapping para copiar não leva endereços', () {
    final z = ZapStats()
      ..record('RTC', const Duration(milliseconds: 800))
      ..record('TCV', const Duration(milliseconds: 1200));
    final text = zapReport(z);
    expect(text, contains('2 medidas'));
    expect(text, contains('TCV: 1.20 s'));
    expect(text, isNot(contains('http')));
  });
}
