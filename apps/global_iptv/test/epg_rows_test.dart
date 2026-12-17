import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/epg.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/tv/epg_rows.dart';

PlaylistEntry _ch(int id) => PlaylistEntry(
  title: 'Canal $id',
  url: Uri.parse('https://tv.example.invalid/live/u/p/$id.ts'),
  epgId: '$id',
);

final _now = DateTime.utc(2026, 12, 17, 20, 10);

List<EpgProgram> _guide(String now, String next) => [
  EpgProgram(
    title: now,
    start: DateTime.utc(2026, 12, 17, 20),
    end: DateTime.utc(2026, 12, 17, 21),
  ),
  EpgProgram(
    title: next,
    start: DateTime.utc(2026, 12, 17, 21),
    end: DateTime.utc(2026, 12, 17, 22),
  ),
];

void main() {
  test(
    'no máximo 4 pedidos de cada vez; linhas que saem são canceladas',
    () async {
      final pending = <String, Completer<List<EpgProgram>>>{};
      final scheduler = EpgRowScheduler((c) {
        return (pending[c.epgId!] = Completer()).future;
      }, clock: () => _now);
      final ready = <int>[];
      final callbacks = {for (var i = 0; i < 10; i++) i: () => ready.add(i)};
      for (var i = 0; i < 10; i++) {
        scheduler.request(_ch(i), callbacks[i]!);
      }
      expect(scheduler.running, 4);
      expect(scheduler.queued, 6);

      // A linha 5 saiu do ecrã antes de começar: não chega a ser pedida.
      scheduler.cancel(_ch(5), callbacks[5]!);
      pending['0']!.complete(_guide('Jornal', 'Futebol'));
      await Future<void>.delayed(Duration.zero);
      expect(ready, [0]);
      expect(pending.keys, containsAll(['4']));
      expect(pending.containsKey('5'), isFalse);
      expect(scheduler.running, 4);

      // Em cache: novo pedido não vai à rede.
      final before = pending.length;
      scheduler.request(_ch(0), () {});
      expect(pending.length, before);
      expect(scheduler.peek(_ch(0))!.first.title, 'Jornal');
    },
  );

  test('pedido lento desiste e fica vazio (nunca preso a carregar)', () async {
    final scheduler = EpgRowScheduler(
      (c) => Completer<List<EpgProgram>>().future,
      timeout: const Duration(milliseconds: 20),
      clock: () => _now,
    );
    var done = false;
    scheduler.request(_ch(1), () => done = true);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(done, isTrue);
    expect(scheduler.peek(_ch(1)), isEmpty);
    expect(scheduler.running, 0);
  });

  testWidgets('linha mostra agora e a seguir', (tester) async {
    final scheduler = EpgRowScheduler(
      (c) async => _guide('Jornal da Noite', 'Futebol'),
      clock: () => _now,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NowNextLine(
            channel: _ch(3),
            scheduler: scheduler,
            now: () => _now,
          ),
        ),
      ),
    );
    expect(find.textContaining('Agora'), findsNothing);
    await tester.pump();
    expect(find.textContaining('Agora: Jornal da Noite'), findsOneWidget);
    expect(find.textContaining('Futebol'), findsOneWidget);
  });
}
