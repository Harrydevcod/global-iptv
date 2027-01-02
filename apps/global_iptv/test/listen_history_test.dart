import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/audio_session.dart';
import 'package:global_iptv/core/listen_history.dart';
import 'package:global_iptv/core/profile_scope.dart';

import 'audio_session_test.dart' show FakeBackend;

const radio = AudioTrack(
  path: 'https://radio.example/stream',
  title: 'Rádio Morabeza',
  live: true,
  source: 'radio',
);
const episode = AudioTrack(
  path: 'https://pod.example/ep1.mp3',
  title: 'Episódio 1',
  subtitle: 'Programa',
  restricted: true,
  source: 'podcast',
);
const song = AudioTrack(path: '/m/1.mp3', title: 'Faixa 1');

Future<void> rec(
  ListenHistory h,
  AudioTrack t,
  int seconds, {
  int total = 600,
  bool done = false,
  DateTime? now,
}) => h.record(
  t,
  position: Duration(seconds: seconds),
  duration: Duration(seconds: total),
  done: done,
  audiobook: false,
  now: now,
);

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    privateMode = false;
    kidsProfileActive = false;
  });

  test('rádio entra logo; faixas só depois de 15 s', () async {
    final h = ListenHistory();
    await rec(h, radio, 0, total: 0);
    await rec(h, song, 5);
    expect(h.items.map((l) => l.title), ['Rádio Morabeza']);
    expect(h.items.single.kind, ListenKind.radio);
    expect(h.items.single.fraction, isNull);
    await rec(h, song, 40);
    expect(h.items.first.title, 'Faixa 1');
    expect(h.items.first.position, const Duration(seconds: 40));
  });

  test('o mais recente fica primeiro, sem repetidos, e acabado sai', () async {
    final h = ListenHistory();
    await rec(h, episode, 60);
    await rec(h, radio, 0, total: 0);
    await rec(h, episode, 120);
    expect(h.items.map((l) => l.kind), [ListenKind.podcast, ListenKind.radio]);
    expect(h.items.first.remaining, const Duration(seconds: 480));
    await rec(h, episode, 590);
    expect(h.items.map((l) => l.kind), [ListenKind.radio]);
  });

  test('fica guardado entre aberturas e por perfil', () async {
    await rec(ListenHistory(), episode, 60);
    final again = ListenHistory();
    await again.load();
    expect(again.items.single.title, 'Episódio 1');
    expect(again.items.single.restricted, isTrue);
    activeProfileId = 'p2';
    final other = ListenHistory();
    await other.load();
    expect(other.items, isEmpty);
    activeProfileId = 'default';
  });

  test('modo anónimo não grava; Crianças não vê rádio nem podcasts', () async {
    final h = ListenHistory();
    privateMode = true;
    await rec(h, song, 60);
    expect(h.items, isEmpty);
    privateMode = false;
    await rec(h, song, 60);
    await rec(h, episode, 60);
    await rec(h, radio, 0, total: 0);
    kidsProfileActive = true;
    expect(h.visible.map((l) => l.title), ['Faixa 1']);
  });

  test('remover e limpar', () async {
    final h = ListenHistory();
    await rec(h, song, 60);
    await rec(h, radio, 0, total: 0);
    await h.remove(radio.path);
    expect(h.items.single.title, 'Faixa 1');
    await h.clear();
    expect(h.items, isEmpty);
  });

  test('a sessão de áudio avisa ao abrir rádio e ao guardar', () async {
    final calls = <(String, bool)>[];
    final s = AudioSession(backend: FakeBackend.new)
      ..onListen = (t, p, d, done, book, queue) => calls.add((t.title, t.live));
    await s.playQueue([radio], 0);
    expect(calls.first, ('Rádio Morabeza', true));
    await s.stop();
    expect(calls.length, greaterThanOrEqualTo(2));
    expect(ListenHistory.kindOf(radio), ListenKind.radio);
    expect(ListenHistory.kindOf(episode), ListenKind.podcast);
    expect(ListenHistory.kindOf(song), ListenKind.local);
  });

  test('toTrack recria a faixa com a mesma origem', () {
    final l = Listened.fromJson({
      'k': 'podcast',
      'p': episode.path,
      't': 'Episódio 1',
      'pos': 1000,
      'dur': 4000,
      'at': 0,
    })!;
    final t = l.toTrack();
    expect(t.source, 'podcast');
    expect(t.live, isFalse);
    expect(l.fraction, 0.25);
  });
  test('álbum local guarda a fila toda; rádio e podcast não', () async {
    final h = ListenHistory();
    final album = [
      for (var i = 0; i < 3; i++)
        AudioTrack(path: '/m/$i.mp3', title: 'Faixa $i', group: 'Álbum'),
    ];
    await h.record(
      album[1],
      position: const Duration(seconds: 40),
      duration: const Duration(minutes: 3),
      done: false,
      audiobook: false,
      queue: album,
    );
    expect(h.items.single.queue, ['/m/0.mp3', '/m/1.mp3', '/m/2.mp3']);
    final again = ListenHistory();
    await again.load();
    expect(again.items.single.queue.length, 3);
    await h.record(
      radio,
      position: Duration.zero,
      duration: Duration.zero,
      done: false,
      audiobook: false,
      queue: [radio, radio],
    );
    expect(h.items.first.queue, isEmpty);
  });
}
