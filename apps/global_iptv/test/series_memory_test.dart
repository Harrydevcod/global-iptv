// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/core/series_memory.dart';
import 'package:global_iptv/tv/next_episode.dart';

Duration s(int v) => Duration(seconds: v);

void main() {
  test('aprende o genérico com saltos no início', () {
    expect(learnIntro(null, s(30), s(40)), isNull, reason: 'salto curto');
    expect(learnIntro(null, s(420), s(500)), isNull, reason: 'fora do início');
    final a = learnIntro(null, s(30), s(90))!;
    expect((a.from, a.to, a.n), (s(30), s(90), 1));
    final b = learnIntro(a, s(32), s(94))!;
    expect(b.n, 2);
    expect(b.to, s(92));
    // Abertura muito diferente: recomeça.
    expect(learnIntro(b, s(200), s(300))!.n, 1);
  });

  test('"Saltar genérico" só durante a abertura', () {
    final intro = IntroSpan(s(20), s(90), 2);
    expect(offerSkip(intro, s(0)), isTrue);
    expect(offerSkip(intro, s(84)), isTrue);
    expect(offerSkip(intro, s(86)), isFalse);
    final late = IntroSpan(s(120), s(200), 1);
    expect(offerSkip(late, s(60)), isFalse);
    expect(offerSkip(late, s(118)), isTrue);
    expect(offerSkip(null, s(10)), isFalse);
  });

  test('línguas e chave da série', () {
    expect(sameLang('por', 'pt-BR'), isTrue);
    expect(sameLang('eng', 'pt'), isFalse);
    PlaylistEntry e(String t) => PlaylistEntry(
      title: t,
      url: Uri.parse('https://x.invalid/series/u/p/1.mkv'),
    );
    expect(
      seriesKeyFor([e('Morabeza - S01E02 - Chegada')]),
      seriesKeyFor([e('Morabeza S02E10')]),
    );
    expect(
      seriesKeyFor([e('Morabeza S01E01')]),
      isNot(seriesKeyFor([e('Tarrafal S01E01')])),
    );
  });

  test('guarda por série', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final store = SeriesMemoryStore();
    await store.update('a', (m) => m.copyWith(audio: 'por', text: 'off'));
    await store.update(
      'a',
      (m) => m.copyWith(intro: IntroSpan(s(0), s(60), 1)),
    );
    final again = SeriesMemoryStore();
    final m = await again.get('a');
    expect((m.audio, m.text, m.intro?.to), ('por', 'off', s(60)));
    expect((await again.get('b')).intro, isNull);
  });

  testWidgets('"Ainda está a ver?" continua ou sai', (tester) async {
    var go = 0, out = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: StillWatchingCard(onContinue: () => go++, onExit: () => out++),
      ),
    );
    expect(find.text('Ainda está a ver?'), findsOneWidget);
    await tester.tap(find.text('Continuar a ver'));
    await tester.tap(find.text('Sair'));
    expect((go, out), (1, 1));
  });
}
