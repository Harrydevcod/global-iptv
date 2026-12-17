// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/epg.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/core/reminders.dart';
import 'package:global_iptv/tv/reminder_watcher.dart';

final _channel = PlaylistEntry(
  title: 'RTC',
  url: Uri.parse('http://tv.example.invalid/live/u/p/7.ts'),
  epgId: '7',
);
final _program = EpgProgram(
  title: 'Futebol',
  start: DateTime.utc(2026, 12, 17, 21),
  end: DateTime.utc(2026, 12, 17, 23),
);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('liga, guarda, desliga e avisa só na hora', () async {
    final store = ReminderStore();
    expect(await store.toggle(_channel, _program), isTrue);
    expect(store.has(_channel, _program), isTrue);

    final reloaded = ReminderStore();
    await reloaded.load();
    expect(reloaded.has(_channel, _program), isTrue);
    expect(await reloaded.takeDue(DateTime.utc(2026, 12, 17, 20, 50)), isEmpty);
    final due = await reloaded.takeDue(DateTime.utc(2026, 12, 17, 20, 59, 30));
    expect(due.single.title, 'Futebol');
    expect(due.single.channel.epgId, '7');
    expect(reloaded.has(_channel, _program), isFalse, reason: 'avisa uma vez');

    expect(await store.toggle(_channel, _program), isFalse);
  });

  test('lembretes que já passaram são apagados sem aviso', () async {
    final store = ReminderStore();
    await store.toggle(_channel, _program);
    expect(await store.takeDue(DateTime.utc(2026, 12, 17, 22)), isEmpty);
    expect(store.all, isEmpty);
  });

  testWidgets('cartão "A começar" com Ver agora', (tester) async {
    final store = ReminderStore();
    await store.toggle(_channel, _program);
    Reminder? watched;
    await tester.pumpWidget(
      MaterialApp(
        home: ReminderWatcher(
          store: store,
          clock: () => DateTime.utc(2026, 12, 17, 21, 2),
          onWatch: (r) => watched = r,
          child: const Scaffold(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('A começar'), findsOneWidget);
    expect(find.text('Futebol'), findsOneWidget);
    await tester.tap(find.text('Ver agora'));
    await tester.pumpAndSettle();
    expect(watched?.channel.title, 'RTC');
    expect(find.text('A começar'), findsNothing);
  });
}
