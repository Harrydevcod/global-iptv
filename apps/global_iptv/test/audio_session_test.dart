import 'dart:async';
import 'dart:io';
import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:global_iptv/core/local_library.dart';
import 'package:global_iptv/core/media_controls.dart';
import 'package:global_iptv/tv/audio_player_screen.dart';

class FakeBackend implements AudioBackend {
  final pos = StreamController<Duration>.broadcast(sync: true);
  final dur = StreamController<Duration>.broadcast(sync: true);
  final play_ = StreamController<bool>.broadcast(sync: true);
  final done = StreamController<bool>.broadcast(sync: true);
  final opened = <(String, Duration)>[];
  double rate = 1;
  bool disposed = false;

  @override
  Stream<Duration> get position => pos.stream;
  @override
  Stream<Duration> get duration => dur.stream;
  @override
  Stream<bool> get playing => play_.stream;
  @override
  Stream<bool> get completed => done.stream;

  @override
  Future<void> open(String path, {Duration start = Duration.zero}) async {
    opened.add((path, start));
    dur.add(const Duration(minutes: 3));
  }

  @override
  Future<void> play() async => play_.add(true);
  @override
  Future<void> pause() async => play_.add(false);
  @override
  Future<void> seek(Duration to) async => pos.add(to);
  @override
  Future<void> setRate(double r) async => rate = r;
  @override
  Future<Map<String, String>> tags() async => {'artist': 'Artista'};
  @override
  Future<void> dispose() async => disposed = true;
}

List<AudioTrack> tracks(int n) => [
  for (var i = 0; i < n; i++)
    AudioTrack(path: '/m/$i.mp3', title: 'Faixa $i', group: 'Álbum'),
];

void main() {
  late FakeBackend fake;
  late AudioSession s;
  setUp(() {
    fake = FakeBackend();
    s = AudioSession(backend: () => fake, random: Random(1));
  });

  test('rádio em direto não grava progresso como ficheiro local', () async {
    var saves = 0;
    s.onProgress = (_, _, _) => saves++;
    await s.playQueue(const [
      AudioTrack(path: 'https://example.test/live', title: 'Rádio', live: true),
    ], 0);
    fake.pos.add(const Duration(seconds: 40));
    await s.stop();
    expect(saves, 0);
  });

  test('parar após terminar não repõe o progresso do episódio', () async {
    final saved = <bool>[];
    await s.playQueue([
      AudioTrack(
        path: 'https://example.test/e.mp3',
        title: 'Episódio',
        restricted: true,
        onProgress: (_, _, done) => saved.add(done),
      ),
    ], 0);
    fake.pos.add(const Duration(minutes: 2));
    fake.done.add(true);
    await Future<void>.delayed(Duration.zero);
    await s.stop();
    expect(saved.last, isTrue);
  });

  testWidgets('rádio mostra emissão em direto sem duração nem procura', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(bottomNavigationBar: AudioMiniBar(session: s)),
      ),
    );
    await tester.runAsync(
      () => s.playQueue(const [
        AudioTrack(
          path: 'https://example.test/live',
          title: 'Rádio',
          live: true,
        ),
      ], 0),
    );
    fake.pos.add(const Duration(seconds: 40));
    await tester.pump();
    final state = MediaControlsBridge.stateOf(s)!;
    expect(state['duration'], 0);
    expect(state['position'], 0);
    expect(state['live'], isTrue);
    await s.seek(const Duration(seconds: 10));
    expect(s.position, const Duration(seconds: 40));
    await tester.tap(find.byKey(const Key('audio-mini')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('audio-em-direto')), findsOneWidget);
    expect(find.byKey(const Key('audio-tempo')), findsNothing);
    expect(find.byKey(const Key('audio-anterior')), findsNothing);
    expect(find.byKey(const Key('audio-seguinte')), findsNothing);
    await tester.runAsync(s.stop);
    await tester.pumpAndSettle();
  });

  test('fila, seguinte, anterior e fim', () async {
    await s.playQueue(tracks(3), 1);
    expect(s.current!.title, 'Faixa 1');
    expect(s.playing, isTrue);
    expect(s.subtitle, 'Artista');
    expect(s.upNext.map((t) => t.title), ['Faixa 2']);

    await s.next();
    expect(s.index, 2);
    await s.next(); // fim sem repetir: fica
    expect(s.index, 2);

    // Anterior: no início da faixa volta à de trás.
    await s.previous();
    expect(s.index, 1);
    // Com mais de 3 s, recomeça a mesma.
    fake.pos.add(const Duration(seconds: 30));
    await s.previous();
    expect(s.index, 1);
    expect(s.position, Duration.zero);

    // Acaba a última: para.
    await s.jumpTo(2);
    fake.done.add(true);
    await Future<void>.delayed(Duration.zero);
    expect(s.index, 2);
    expect(s.playing, isFalse);
  });

  test('repetir todas, repetir uma e aleatório', () async {
    await s.playQueue(tracks(3), 2);
    s.cycleRepeat(); // todas
    fake.done.add(true);
    await Future<void>.delayed(Duration.zero);
    expect(s.index, 0);
    s.cycleRepeat(); // uma
    final before = fake.opened.length;
    fake.done.add(true);
    await Future<void>.delayed(Duration.zero);
    expect(s.index, 0);
    expect(fake.opened.length, before + 1);

    s.toggleShuffle();
    expect(s.index, 0); // a que toca não muda
    expect(s.upNext.map((t) => t.path).toSet(), {'/m/1.mp3', '/m/2.mp3'});
    s.toggleShuffle();
    expect(s.upNext.map((t) => t.title), ['Faixa 1', 'Faixa 2']);
  });

  test('audiolivro: retoma, saltos, velocidade e progresso', () async {
    final saved = <(String, Duration)>[];
    s.onProgress = (p, pos, dur) => saved.add((p, pos));
    await s.playQueue(
      tracks(2),
      0,
      audiobook: true,
      resume: const Duration(minutes: 1),
    );
    expect(fake.opened.last.$2, const Duration(minutes: 1));
    await s.setSpeed(1.5);
    expect(fake.rate, 1.5);
    fake.pos.add(const Duration(minutes: 1));
    await s.skip(const Duration(seconds: 30));
    expect(s.position, const Duration(minutes: 1, seconds: 30));
    await s.skip(const Duration(minutes: -5));
    expect(s.position, Duration.zero);

    fake.pos.add(const Duration(minutes: 2));
    await s.toggle(); // pausa guarda
    expect(saved.last, ('/m/0.mp3', const Duration(minutes: 2)));
    fake.done.add(true);
    await Future<void>.delayed(Duration.zero);
    expect(saved.any((x) => x.$2 == const Duration(minutes: 3)), isTrue);
    expect(s.index, 1);
    // Uma fila de música volta à velocidade normal.
    await s.playQueue(tracks(1), 0);
    expect(fake.rate, 1);
  });

  test('temporizador: no fim da faixa para em vez de seguir', () async {
    await s.playQueue(tracks(2), 0);
    s.setSleep(endOfTrack: true);
    fake.done.add(true);
    await Future<void>.delayed(Duration.zero);
    expect(s.index, 0);
    expect(s.sleepAtEnd, isFalse);
    s.setSleep(after: const Duration(minutes: 15));
    expect(s.sleepAt, isNotNull);
    s.setSleep();
    expect(s.sleepAt, isNull);
    await s.stop();
    expect(s.active, isFalse);
    expect(fake.disposed, isTrue);
  });

  test('letra .lrc', () {
    final l = parseLrc(
      '[ar:Alguém]\n[00:01.50]Um\n[00:04.00][00:10.00]Refrão\n[00:07.2]Dois',
    );
    expect(l.map((x) => x.text), ['Um', 'Refrão', 'Dois', 'Refrão']);
    expect(l[2].at, const Duration(seconds: 7, milliseconds: 200));
    expect(lyricIndexAt(l, const Duration(seconds: 1)), -1);
    expect(lyricIndexAt(l, const Duration(seconds: 5)), 1);
    expect(lyricIndexAt(l, const Duration(seconds: 11)), 3);
  });

  testWidgets('mini-barra abre "A tocar" e os controlos mexem', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: const SizedBox(),
          bottomNavigationBar: AudioMiniBar(session: s),
        ),
      ),
    );
    expect(find.byKey(const Key('audio-mini')), findsNothing);
    await tester.runAsync(() => s.playQueue(tracks(3), 0));
    await tester.pump();
    expect(find.byKey(const Key('audio-mini')), findsOneWidget);
    await tester.tap(find.byKey(const Key('audio-mini')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('audio-titulo')), findsOneWidget);
    expect(find.text('Faixa 1'), findsOneWidget); // a seguir
    await tester.tap(find.byKey(const Key('audio-tocar')));
    await tester.pump();
    expect(s.playing, isFalse);
    await tester.tap(find.byKey(const Key('audio-seguinte')));
    await tester.pump();
    expect(s.index, 1);
    await tester.tap(find.byKey(const Key('audio-aleatorio')));
    await tester.pump();
    expect(s.shuffle, isTrue);
    await tester.tap(find.byKey(const Key('audio-ver-letra')));
    await tester.pump();
    expect(find.textContaining('.lrc'), findsOneWidget);
    // Fechar na mini-barra fecha também o ecrã.
    await tester.runAsync(s.stop);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('audio-titulo')), findsNothing);
  });

  test('ecrã de bloqueio: manda o estado e obedece aos botões', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('teste/media');
    final sent = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final bridge = MediaControlsBridge(s, channel: channel, enabled: true)
      ..start();
    addTearDown(bridge.dispose);

    await s.playQueue(tracks(3), 0);
    await Future<void>.delayed(Duration.zero);
    final last = sent.lastWhere((c) => c.method == 'update');
    final args = last.arguments as Map;
    expect(args['title'], 'Faixa 0');
    expect(args['artist'], 'Artista');
    expect(args['playing'], isTrue);
    expect(args['duration'], const Duration(minutes: 3).inMilliseconds);

    // A posição a andar normalmente não manda nada de novo.
    final count = sent.length;
    fake.pos.add(const Duration(milliseconds: 300));
    expect(sent.length, count);
    // Um salto manda.
    fake.pos.add(const Duration(minutes: 2));
    await Future<void>.delayed(Duration.zero);
    expect(sent.length, count + 1);

    // Botões vindos do Android.
    Future<void> press(String method, [Object? args]) =>
        messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(MethodCall(method, args)),
          (_) {},
        );
    await press('pause');
    expect(s.playing, isFalse);
    await press('play');
    expect(s.playing, isTrue);
    await press('next');
    expect(s.index, 1);
    await press('seek', 90000);
    expect(s.position, const Duration(seconds: 90));
    await press('stop');
    await Future<void>.delayed(Duration.zero);
    expect(s.active, isFalse);
    expect(sent.last.method, 'release');
  });

  group('juntar e separar', () {
    late Directory tmp;
    setUp(() async => tmp = await Directory.systemTemp.createTemp('juntar'));
    tearDown(() => tmp.delete(recursive: true));

    void touch(String rel) {
      final f = File('${tmp.path}/$rel');
      f.parent.createSync(recursive: true);
      f.writeAsStringSync('x');
    }

    test('junta o mesmo filme e separa uma série misturada', () async {
      touch('disco/A/Dune (2021)/Dune (2021).mkv');
      touch('disco/B/Duna 2021 4K/Duna.2021.2160p.mkv');
      touch('disco/Séries/The Office/Season 1/The Office S01E01.mkv');
      touch('disco/Séries/The Office/Season 1/The Office S01E02.mkv');
      touch('disco/Séries UK/The Office/Series 1/The Office S01E01.mkv');
      final data = Directory('${tmp.path}/dados')..createSync();
      final lib = LocalLibrary(directory: () async => data)..probeFiles = false;
      await lib.addSource('${tmp.path}/disco', LocalKind.auto);

      final dune = lib.catalog.films.firstWhere((m) => m.title == 'Dune');
      final duna = lib.catalog.films.firstWhere((m) => m.title == 'Duna');
      await lib.mergeTitles(duna.key, dune.key);
      final merged = lib.catalog.films.where((m) => m.year == 2021).toList();
      expect(merged, hasLength(1));
      expect(merged.single.versions, hasLength(2));
      expect(merged.single.merged, {duna.key});

      final office = lib.catalog.series.firstWhere(
        (x) => x.title == 'The Office',
      );
      final folders = lib.videoFolders(office);
      expect(folders, hasLength(2));
      final uk = folders.firstWhere((f) => f.contains('UK'));
      await lib.splitFolder(uk, 'The Office UK');
      final names = {for (final x in lib.catalog.series) x.title};
      expect(names, containsAll(['The Office', 'The Office UK']));
      expect(
        lib.catalog.series.firstWhere((x) => x.title == 'The Office').episodes,
        hasLength(2),
      );

      // Guardado: outra sessão vê o mesmo; desfazer volta ao início.
      final again = LocalLibrary(directory: () async => data);
      await again.load();
      expect(again.catalog.films.where((m) => m.year == 2021), hasLength(1));
      final split = again.catalog.series.firstWhere((x) => x.isSplit);
      await again.unsplit(split.key.substring('split:'.length));
      await again.unmerge(dune.key);
      expect(again.catalog.films.where((m) => m.year == 2021), hasLength(2));
      expect(again.catalog.series.where((x) => x.isSplit), isEmpty);
    });
  });
}
