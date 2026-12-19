import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/local_library.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/tv/local_screen.dart';

/// Deixa acabar a leitura de pastas (IO real) e redesenha.
Future<void> settleIo(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await tester.pump();
  }
}

void main() {
  late Directory tmp;
  late LocalLibrary lib;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('local_screen');
    for (final rel in [
      'disco/Filmes/Free Solo (2018)/Free Solo (2018) - 1080p.mp4',
      'disco/Filmes/Free Solo (2018)/Free Solo (2018) - 4K.mkv',
      'disco/Filmes/Free Solo (2018)/Free Solo (2018) - 1080p.pt.srt',
      'disco/Séries/Dark (2017)/Season 01/Dark S01E01.mkv',
      'disco/Séries/Dark (2017)/Season 01/Dark S01E02.mkv',
      'disco/Séries/Dark (2017)/Season 02/Dark S02E01.mkv',
    ]) {
      final f = File('${tmp.path}/$rel');
      await f.parent.create(recursive: true);
      await f.writeAsString('x');
    }
    final data = Directory('${tmp.path}/dados')..createSync();
    lib = LocalLibrary(directory: () async => data);
    await lib.addSource('${tmp.path}/disco', LocalKind.auto);
  });
  tearDown(() => tmp.delete(recursive: true));

  Future<void> pump(
    WidgetTester tester,
    void Function(List<PlaylistEntry>, int) played,
  ) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(
      () => tester.pumpWidget(
        MaterialApp(
          home: LocalLibraryScreen(
            library: lib,
            onPlay: (_, entries, index) => played(entries, index),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
  }

  testWidgets('filas, escolher versão e tocar episódios seguidos', (
    tester,
  ) async {
    List<PlaylistEntry>? entries;
    int? index;
    await pump(tester, (e, i) {
      entries = e;
      index = i;
    });
    expect(find.text('Filmes (1)'), findsOneWidget);
    expect(find.text('Séries (1)'), findsOneWidget);
    expect(find.text('Free Solo'), findsOneWidget);

    // Duas versões: pergunta qual.
    await tester.tap(find.text('Free Solo'));
    await tester.pumpAndSettle();
    expect(find.text('4K'), findsOneWidget);
    await tester.tap(find.text('1080p'));
    await tester.pumpAndSettle();
    expect(entries!.single.url.scheme, 'file');
    expect(
      entries!.single.url.toFilePath(),
      endsWith('Free Solo (2018) - 1080p.mp4'),
    );
    expect(
      lib.subtitlesFor(entries!.single.url.toFilePath()).single.language,
      'pt',
    );

    // Série: temporadas e episódios; toca a lista toda a partir do escolhido.
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(find.text('Temporada 1'), findsOneWidget);
    expect(find.text('Temporada 2'), findsOneWidget);
    await tester.tap(find.text('Episódio 2'));
    await tester.pumpAndSettle();
    expect(entries, hasLength(3));
    expect(index, 1);
    expect(entries![2].title, contains('S02E01'));
  });

  testWidgets('sem fontes mostra como começar', (tester) async {
    final empty = LocalLibrary(directory: () async => tmp);
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: LocalLibraryScreen(library: empty, onPlay: (_, _, _) {}),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    expect(find.byKey(const Key('local-adicionar-vazio')), findsOneWidget);
    await tester.tap(find.byKey(const Key('local-adicionar-vazio')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('local-opcao-pasta')), findsOneWidget);
    expect(find.byKey(const Key('local-opcao-disco')), findsOneWidget);
  });

  testWidgets('navegador de pastas entra e escolhe', (tester) async {
    String? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => chosen = await showFolderBrowser(
              context,
              volumes: [LocalVolume('${tmp.path}/disco', 'Pen')],
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pen'));
    await settleIo(tester);
    expect(find.text('Filmes'), findsOneWidget);
    await tester.tap(find.text('Filmes'));
    await settleIo(tester);
    await tester.tap(find.byKey(const Key('local-usar-pasta')));
    await tester.pumpAndSettle();
    expect(chosen, '${tmp.path}/disco/Filmes');
  });
}
