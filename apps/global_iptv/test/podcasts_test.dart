import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/podcasts.dart';
import 'package:global_iptv/core/profile_scope.dart';
import 'package:global_iptv/core/profiles.dart';
import 'package:global_iptv/core/audio_session.dart';
import 'package:global_iptv/tv/podcasts_screen.dart';
import 'package:global_iptv/tv/audio_player_screen.dart';

import 'radio_test.dart' show FakeAudioBackend;

const rss = '''<?xml version="1.0"?><rss><channel><title>Um programa</title>
<item><title>Episódio 1</title><enclosure url="https://example.test/one.mp3" type="audio/mpeg"/></item>
<item><title>Inválido</title><enclosure url="file:///secret"/></item>
<item><title>Episódio 2</title><enclosure url="two.mp3"/></item>
</channel></rss>''';

class FakePodcastDirectory extends PodcastDirectory {
  @override
  Future<PodcastFeed> fetch(String address) async =>
      PodcastFeed.parse(rss, Uri.parse('https://example.test/feed'));

  @override
  Future<List<PodcastSearchResult>> search(String term) async => [
    const PodcastSearchResult(
      title: 'Programa encontrado',
      author: 'Autor',
      feedUrl: 'https://example.test/feed',
    ),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    activeProfileId = 'default';
    kidsProfileActive = false;
  });
  tearDown(() {
    activeProfileId = 'default';
    kidsProfileActive = false;
  });

  test('RSS valida endereços e resolve episódios relativos', () {
    final feed = PodcastFeed.parse(rss, Uri.parse('https://example.test/feed'));
    expect(feed.title, 'Um programa');
    expect(feed.episodes.map((e) => e.url), [
      'https://example.test/one.mp3',
      'https://example.test/two.mp3',
    ]);
    expect(
      () => PodcastFeed.parse(
        '<!DOCTYPE rss><rss/>',
        Uri.parse('https://example.test/'),
      ),
      throwsFormatException,
    );
    expect(podcastHttpUri('https://user:secret@example.test/'), isNull);
  });

  test('catálogo rejeita entradas sem feed válido', () {
    expect(
      PodcastSearchResult.fromJson({
        'kind': 'podcast',
        'collectionName': 'Programa',
        'artistName': 'Autor',
        'feedUrl': 'https://example.test/feed',
      })?.title,
      'Programa',
    );
    expect(
      PodcastSearchResult.fromJson({
        'kind': 'podcast',
        'collectionName': 'Programa',
        'feedUrl': 'file:///secret',
      }),
      isNull,
    );
    expect(
      PodcastSearchResult.fromJson({
        'kind': 'song',
        'collectionName': 'Programa',
        'feedUrl': 'https://example.test/feed',
      }),
      isNull,
    );
  });

  test('assinaturas são isoladas e removidas com o perfil', () async {
    final profiles = ProfileStore();
    final profile = await profiles.add('Outro');
    activeProfileId = profile.id;
    await PodcastStore().add(
      PodcastFeed.parse(rss, Uri.parse('https://example.test/feed')),
    );
    activeProfileId = 'default';
    final initial = PodcastStore();
    await initial.load();
    expect(initial.subscriptions, isEmpty);
    await profiles.remove(profile.id);
    activeProfileId = profile.id;
    final removed = PodcastStore();
    await removed.load();
    expect(removed.subscriptions, isEmpty);
  });

  test(
    'ao mudar para Crianças a reprodução do podcast é interrompida',
    () async {
      final backend = FakeAudioBackend();
      final session = AudioSession(backend: () => backend);
      final profiles = ProfileStore(audio: session);
      final kids = await profiles.add('Crianças', kids: true);
      final episode = PodcastFeed.parse(
        rss,
        Uri.parse('https://example.test/feed'),
      ).episodes.first;
      await session.playQueue(
        [episode.toTrack('Um programa')],
        0,
        audiobook: true,
      );
      await profiles.select(kids.id);
      expect(session.active, isFalse);
    },
  );

  testWidgets('adiciona RSS e abre episódio no leitor', (tester) async {
    final backend = FakeAudioBackend();
    final session = AudioSession(backend: () => backend);
    await tester.pumpWidget(
      MaterialApp(
        home: PodcastsScreen(
          directory: FakePodcastDirectory(),
          session: session,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      'https://example.test/feed',
    );
    await tester.tap(find.text('Adicionar'));
    await tester.pumpAndSettle();
    expect(find.text('Episódio 1'), findsOneWidget);
    await tester.tap(find.text('Episódio 1'));
    await tester.pumpAndSettle();
    expect(backend.opened, 'https://example.test/one.mp3');
    expect(session.current?.restricted, isTrue);
    await session.stop();
  });

  testWidgets('pesquisa no catálogo e abre o programa', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: PodcastsScreen(directory: FakePodcastDirectory())),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'programa');
    await tester.tap(find.text('Pesquisar'));
    await tester.pumpAndSettle();
    expect(find.text('Programa encontrado'), findsOneWidget);
    await tester.tap(find.text('Programa encontrado'));
    await tester.pumpAndSettle();
    expect(find.text('Episódio 1'), findsOneWidget);
  });

  test(
    'progresso retoma por perfil, termina e respeita modo anónimo',
    () async {
      final store = PodcastStore();
      await store.load();
      const url = 'https://example.test/one.mp3';
      store.record(
        url,
        const Duration(minutes: 4),
        const Duration(minutes: 20),
        false,
      );
      await store.flush();
      final restored = PodcastStore();
      await restored.load();
      expect(restored.resumeFor(url), const Duration(minutes: 4));
      activeProfileId = 'other';
      final other = PodcastStore();
      await other.load();
      expect(other.resumeFor(url), Duration.zero);
      activeProfileId = 'default';
      privateMode = true;
      restored.record(
        url,
        const Duration(minutes: 9),
        const Duration(minutes: 20),
        false,
      );
      privateMode = false;
      expect(restored.resumeFor(url), const Duration(minutes: 4));
      restored.record(
        url,
        const Duration(minutes: 20),
        const Duration(minutes: 20),
        true,
      );
      await restored.flush();
      final completed = PodcastStore();
      await completed.load();
      expect(completed.resumeFor(url), Duration.zero);
    },
  );

  testWidgets('reabre episódio no ponto guardado', (tester) async {
    const url = 'https://example.test/one.mp3';
    FlutterSecureStorage.setMockInitialValues({
      'global_podcast_progress_v1': jsonEncode({url: 240000}),
    });
    final store = PodcastStore();
    final backend = FakeAudioBackend();
    final session = AudioSession(backend: () => backend);
    await tester.pumpWidget(
      MaterialApp(
        home: PodcastsScreen(
          directory: FakePodcastDirectory(),
          store: store,
          session: session,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      'https://example.test/feed',
    );
    await tester.tap(find.text('Adicionar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Episódio 1'));
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingScreen), findsOneWidget);
    expect(backend.start, const Duration(minutes: 4));
    await session.seek(const Duration(minutes: 7));
    await session.stop();
    expect(store.resumeFor(url), const Duration(minutes: 7));
    await tester.pumpAndSettle();
    expect(find.text('Episódio 1'), findsOneWidget);
    expect(find.text('Retomar em 7 min'), findsOneWidget);
  });

  testWidgets('perfil Crianças não abre podcasts', (tester) async {
    kidsProfileActive = true;
    await tester.pumpWidget(const MaterialApp(home: PodcastsScreen()));
    expect(
      find.text('Podcasts indisponíveis no perfil Crianças.'),
      findsOneWidget,
    );
  });
}
