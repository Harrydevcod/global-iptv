// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/core/watch_progress.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/next_episode.dart';
import 'package:global_iptv/xtream_screen.dart';

PlaylistEntry _ep(String id, {String pass = 'p'}) => PlaylistEntry(
  title: 'Episódio $id',
  url: Uri.parse('http://tv.example.invalid:8080/series/u/$pass/$id.mkv'),
);

Duration _m(int minutes) => Duration(minutes: minutes);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('chave sem palavra-passe e formato da posição', () {
    expect(vodKey(_ep('9')), vodKey(_ep('9', pass: 'nova')));
    expect(vodKey(_ep('9')), isNot(contains('|p|')));
    expect(formatPosition(const Duration(minutes: 62, seconds: 5)), '1:02:05');
    expect(formatPosition(const Duration(minutes: 12, seconds: 4)), '12:04');
  });

  test('retoma, ignora o início, esquece quando acaba e sobrevive', () async {
    final progress = WatchProgress();
    await progress.record(_ep('1'), const Duration(seconds: 10), _m(40));
    expect(progress.resumeAt(_ep('1')), isNull); // pouco visto

    await progress.record(_ep('1'), _m(12), _m(40), now: DateTime(2026, 1, 1));
    await progress.record(_ep('2'), _m(5), _m(40), now: DateTime(2026, 1, 2));
    final reopened = WatchProgress();
    await reopened.load();
    expect(reopened.resumeAt(_ep('1', pass: 'nova')), _m(12));
    expect(reopened.inProgress.map((w) => w.entry.title), [
      'Episódio 2',
      'Episódio 1',
    ]);

    await reopened.record(_ep('1'), _m(39), _m(40)); // > 95%: visto
    expect(reopened.resumeAt(_ep('1')), isNull);
    expect(reopened.inProgress, hasLength(1));
  });

  testWidgets('cartão do próximo episódio: Ver agora com foco', (tester) async {
    var played = 0, cancelled = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NextEpisodeCard(
            title: 'Episódio 3',
            seconds: 7,
            onPlay: () => played++,
            onCancel: () => cancelled++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Próximo episódio em 7 s'), findsOneWidget);
    await tester.tap(find.text('Ver agora'));
    await tester.tap(find.text('Cancelar'));
    expect((played, cancelled), (1, 1));
  });

  testWidgets('episódios abrem com a lista da série por ordem', (tester) async {
    final opened = <String>[];
    final client = _Series();
    await tester.pumpWidget(
      MaterialApp(
        home: EpisodesScreen(
          client: client,
          series: const XtreamItem(
            id: '5',
            name: 'Série',
            kind: XtreamKind.series,
          ),
          onPlay: (_, _, _) => opened.add('sem lista'),
          onPlayEpisodes: (_, episodes, index) =>
              opened.add('${episodes.map((e) => e.title).join(',')}@$index'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Temporada 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('S1E2'));
    expect(opened, ['S1E1,S1E2,S2E1@1']);
  });
}

class _Series extends XtreamClient {
  _Series()
    : super(
        server: 'http://tv.example.invalid:8080',
        username: 'u',
        password: 'p',
      );
  @override
  Future<Map<String, List<XtreamItem>>> episodes(String seriesId) async => {
    '2': const [
      XtreamItem(
        id: '21',
        name: 'S2E1',
        kind: XtreamKind.series,
        extension: 'mkv',
      ),
    ],
    '1': const [
      XtreamItem(
        id: '11',
        name: 'S1E1',
        kind: XtreamKind.series,
        extension: 'mkv',
      ),
      XtreamItem(
        id: '12',
        name: 'S1E2',
        kind: XtreamKind.series,
        extension: 'mkv',
      ),
    ],
  };
}
