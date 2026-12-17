// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/trailer_source.dart';
import 'package:global_iptv/tv/trailer_screen.dart';

void main() {
  test('id do YouTube em vários formatos', () {
    const id = 'dQw4w9WgXcQ';
    for (final raw in [
      id,
      'https://www.youtube.com/watch?v=$id',
      'https://youtu.be/$id',
      'https://www.youtube.com/embed/$id',
      'https://m.youtube.com/shorts/$id',
    ]) {
      expect(youtubeIdOf(raw), id, reason: raw);
    }
    expect(youtubeIdOf('https://vimeo.com/123'), isNull);
    expect(youtubeIdOf('<script>'), isNull);
  });

  test('página do leitor leva o id e recusa ids estranhos', () {
    expect(trailerEmbedHtml('dQw4w9WgXcQ'), contains("videoId: 'dQw4w9WgXcQ'"));
    expect(() => trailerEmbedHtml("x'); alert(1); //"), throwsArgumentError);
  });

  Widget app(Widget screen) => MaterialApp(
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => screen),
        ),
        child: const Text('abrir'),
      ),
    ),
  );

  testWidgets('toca dentro da app, OK pausa, setas saltam e Esc fecha', (
    tester,
  ) async {
    final sent = <String>[];
    await tester.pumpWidget(
      app(
        TrailerScreen(
          url: Uri.parse('https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
          title: 'Maré Alta',
          viewBuilder: (html, onError, onReady) {
            onReady(sent.add);
            return const Placeholder(key: ValueKey('leitor'));
          },
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('leitor')), findsOneWidget);
    expect(find.text('Trailer · Maré Alta'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(sent, ['toggle()', 'jump(10)', 'jump(-10)']);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('abrir'), findsOneWidget);
  });

  testWidgets('se o YouTube recusar, oferece abrir fora', (tester) async {
    late void Function(String) error;
    await tester.pumpWidget(
      app(
        TrailerScreen(
          url: Uri.parse('https://youtu.be/dQw4w9WgXcQ'),
          viewBuilder: (html, onError, onReady) {
            error = onError;
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    error('O dono deste trailer não deixa vê-lo fora do YouTube.');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('trailer-youtube')), findsOneWidget);
    expect(find.textContaining('não deixa'), findsOneWidget);
  });

  testWidgets('endereço que não é do YouTube mostra o aviso', (tester) async {
    await tester.pumpWidget(
      app(TrailerScreen(url: Uri.parse('https://vimeo.com/1'))),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('trailer-erro')), findsOneWidget);
  });
}
