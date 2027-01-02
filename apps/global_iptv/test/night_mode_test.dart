// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/night_mode.dart';
import 'package:global_iptv/tv/brand.dart';

void main() {
  tearDown(() => Brand.night = false);

  test('automático: das 19h às 7h', () {
    expect(isNightHour(DateTime(2026, 1, 1, 18, 59)), isFalse);
    expect(isNightHour(DateTime(2026, 1, 1, 19)), isTrue);
    expect(isNightHour(DateTime(2026, 1, 1, 6, 59)), isTrue);
    expect(isNightHour(DateTime(2026, 1, 1, 7)), isFalse);
    expect(nightFor(NightSetting.on, DateTime(2026, 1, 1, 12)), isTrue);
    expect(nightFor(NightSetting.off, DateTime(2026, 1, 1, 22)), isFalse);
  });

  test('muda as cores da marca e guarda a escolha', () async {
    FlutterSecureStorage.setMockInitialValues({});
    var now = DateTime(2026, 1, 1, 12);
    final mode = NightMode(clock: () => now);
    var changes = 0;
    mode.addListener(() => changes++);
    await mode.load();
    expect(mode.active, isFalse);
    final day = Brand.bg;
    now = DateTime(2026, 1, 1, 20);
    mode.evaluate();
    expect(mode.active, isTrue);
    expect(Brand.bg, isNot(day));
    await mode.choose(NightSetting.off);
    expect(mode.active, isFalse);
    expect(changes, 2);
    final again = NightMode(clock: () => now);
    await again.load();
    expect(again.setting, NightSetting.off);
    mode.dispose();
    again.dispose();
    expect(const Color(0xff141d2e), Brand.bg);
  });
}
