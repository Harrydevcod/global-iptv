// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/tv/zap_stats.dart';

Duration _ms(int ms) => Duration(milliseconds: ms);

void main() {
  test('mediana, percentil 90 e canais mais lentos', () {
    final stats = ZapStats();
    expect(stats.median, isNull);
    for (var i = 1; i <= 10; i++) {
      stats.record('C$i', _ms(i * 100));
    }
    stats.record('C1', _ms(3000)); // pior medida do C1
    expect(stats.median, _ms(600));
    expect(stats.p90, _ms(1000));
    expect(stats.slowest(3).map((s) => s.channel), ['C1', 'C10', 'C9']);
    expect(stats.slowest().first.time, _ms(3000));
  });

  test('guarda só as últimas 200 medidas', () {
    final stats = ZapStats();
    for (var i = 0; i < 250; i++) {
      stats.record('C', _ms(i));
    }
    expect(stats.samples.length, 200);
    expect(stats.samples.first.time, _ms(50));
  });

  testWidgets('ecrã de diagnóstico mostra a meta e limpa', (tester) async {
    final stats = ZapStats()
      ..record('RTC', _ms(900))
      ..record('TCV', _ms(1200));
    await tester.pumpWidget(MaterialApp(home: ZapStatsScreen(stats: stats)));
    expect(find.text('Dentro da meta (< 1,5 s)'), findsOneWidget);
    expect(find.text('0.90 s'), findsWidgets);
    await tester.tap(find.text('Limpar medidas'));
    await tester.pump();
    expect(find.text('0 medidas (máx. 200)'), findsOneWidget);
  });
}
