// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/channel_library.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/core/profile_scope.dart';
import 'package:global_iptv/core/watch_progress.dart';
import 'package:global_iptv/tv/history_dialog.dart';
import 'package:global_iptv/tv/settings_screen.dart';

PlaylistEntry _entry(String title, String id) => PlaylistEntry(
  title: title,
  url: Uri.parse('https://tv.example.invalid/live/u/p/$id.ts'),
);

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    privateMode = false;
    privateStreams.clear();
  });
  tearDown(() {
    privateMode = false;
    privateStreams.clear();
  });

  test('modo anónimo: nada fica nos vistos nem em Continuar a ver', () async {
    final library = ChannelLibrary();
    final progress = WatchProgress();
    privateMode = true;
    await library.addRecent(_entry('RTC', '1'));
    await progress.record(
      _entry('Filme', '2'),
      const Duration(minutes: 10),
      const Duration(minutes: 90),
    );
    expect(library.recents, isEmpty);
    expect(progress.inProgress, isEmpty);

    privateMode = false;
    await library.addRecent(_entry('RTC', '1'));
    expect(library.recents.map((e) => e.title), ['RTC']);
  });

  test('conteúdo sensível nunca fica no histórico', () async {
    final library = ChannelLibrary();
    final adult = _entry('Adulto', '9');
    privateStreams.add(adult.url.toString());
    await library.addRecent(adult);
    await library.addRecent(_entry('RTC', '1'));
    expect(library.recents.map((e) => e.title), ['RTC']);
  });

  test('tirar um canal e apagar tudo', () async {
    final library = ChannelLibrary();
    final progress = WatchProgress();
    await library.addRecent(_entry('A', '1'));
    await library.addRecent(_entry('B', '2'));
    await library.removeRecent(_entry('A', '1'));
    expect(library.recents.map((e) => e.title), ['B']);
    await library.clearRecents();
    expect(library.recents, isEmpty);

    await progress.record(
      _entry('Filme', '3'),
      const Duration(minutes: 10),
      const Duration(minutes: 90),
    );
    expect(progress.inProgress, hasLength(1));
    await progress.clearAll();
    expect(progress.inProgress, isEmpty);
    // Guardado: um leitor novo também não vê nada.
    final fresh = WatchProgress();
    await fresh.load();
    expect(fresh.inProgress, isEmpty);
  });

  testWidgets('Gerir: tira um item com OK e fecha ao ficar vazio', (
    tester,
  ) async {
    final removed = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showHistoryDialog(
              context,
              title: 'Vistos recentemente',
              items: const [
                HistoryItem(title: 'A', icon: Icons.tv),
                HistoryItem(title: 'B', icon: Icons.tv),
              ],
              onRemove: (i) async => removed.add(i),
              onClearAll: () async {},
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('B'));
    await tester.pumpAndSettle();
    expect(removed, [1]);
    expect(find.text('B'), findsNothing);
    await tester.tap(find.text('A'));
    await tester.pumpAndSettle();
    expect(removed, [1, 0]);
    expect(find.text('Vistos recentemente'), findsNothing);
  });

  testWidgets('Definições: modo anónimo e apagar vistos', (tester) async {
    tester.view.physicalSize = const Size(1280, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final library = ChannelLibrary();
    await library.addRecent(_entry('RTC', '1'));
    var changes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(
          library: library,
          progress: WatchProgress(),
          onPrivacyChanged: () => changes++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    // A página cresceu: a secção pode estar abaixo do que está construído.
    await tester.scrollUntilVisible(
      find.text('Privacidade'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Privacidade'), findsOneWidget);
    expect(find.text('1 canais neste perfil'), findsOneWidget);

    // A página de Definições é longa: rolar até à opção antes de tocar.
    await tester.ensureVisible(find.text('Modo anónimo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modo anónimo'));
    await tester.pumpAndSettle();
    expect(privateMode, isTrue);

    await tester.ensureVisible(find.text('Apagar vistos recentemente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apagar vistos recentemente'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Apagar'));
    await tester.pumpAndSettle();
    expect(library.recents, isEmpty);
    expect(changes, 2);
  });
}
