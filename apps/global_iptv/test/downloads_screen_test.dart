import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/downloads.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/tv/downloads_screen.dart';

void main() {
  testWidgets('transferências: filmes, séries e gravações; tocar abre o '
      'leitor com os episódios seguidos', (tester) async {
    final dir = Directory.systemTemp.createTempSync('gi_dls');
    addTearDown(() => dir.deleteSync(recursive: true));
    for (final f in ['a.mkv', 'e1.mkv', 'e2.mkv']) {
      File('${dir.path}${Platform.pathSeparator}$f').writeAsBytesSync([1]);
    }
    DownloadItem item(
      String key,
      String title,
      String file, {
      String? s,
      int o = 0,
    }) => DownloadItem(
      key: DownloadManager.keyOf(
        PlaylistEntry(
          title: title,
          url: Uri.parse('http://srv/movie/u/p/$key.mkv'),
        ),
      ),
      title: title,
      url: Uri.parse('http://srv/movie/u/p/$key.mkv'),
      file: file,
      series: s,
      order: o,
      received: 1,
      total: 1,
      state: DownloadState.done,
    );
    FlutterSecureStorage.setMockInitialValues({
      'global_iptv_downloads_v1': jsonEncode([
        item('1', 'Filme A', 'a.mkv').toJson(),
        item('2', 'Ep 1', 'e1.mkv', s: 'Série X', o: 0).toJson(),
        item('3', 'Ep 2', 'e2.mkv', s: 'Série X', o: 1).toJson(),
      ]),
    });
    final m = DownloadManager(directory: () async => dir);
    List<PlaylistEntry>? played;
    int? at;
    await tester.runAsync(() => m.load());
    await tester.pumpWidget(
      MaterialApp(
        home: DownloadsScreen(
          manager: m,
          onPlay: (_, entries, index) {
            played = entries;
            at = index;
          },
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    expect(find.text('Filmes'), findsOneWidget);
    expect(find.text('Série X'), findsOneWidget);
    await tester.tap(find.text('Ep 2'));
    expect(played?.map((e) => e.title), ['Ep 1', 'Ep 2']);
    expect(at, 1);
  });

  testWidgets('transferência a meio tem Cancelar, com confirmação', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('cancelar');
    addTearDown(() => dir.deleteSync(recursive: true));
    final part = File('${dir.path}/f.mkv.part')..writeAsStringSync('xx');
    final item = DownloadItem(
      key: 'k1',
      title: 'Filme B',
      url: Uri.parse('http://srv/movie/u/p/9.mkv'),
      file: 'f.mkv',
      received: 1,
      total: 4,
      state: DownloadState.paused,
    );
    FlutterSecureStorage.setMockInitialValues({
      'global_iptv_downloads_v1': jsonEncode([item.toJson()]),
    });
    final m = DownloadManager(directory: () async => dir);
    await tester.runAsync(() => m.load());
    await tester.pumpWidget(
      MaterialApp(
        home: DownloadsScreen(manager: m, onPlay: (_, _, _) {}),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('cancelar-k1')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('cancelar-transferencia')),
      findsOneWidget,
    );
    await tester.tap(find.text('Continuar a descarregar'));
    await tester.pumpAndSettle();
    expect(m.items, hasLength(1));
    await tester.tap(find.byKey(const ValueKey('cancelar-k1')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(
        find.byKey(const ValueKey('confirmar-cancelar-transferencia')),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(m.items, isEmpty);
    expect(part.existsSync(), isFalse);
  });
}
