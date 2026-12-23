import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/local_library.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/core/parental.dart';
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
    lib = LocalLibrary(directory: () async => data)..probeFiles = false;
    await lib.addSource('${tmp.path}/disco', LocalKind.auto);
  });
  tearDown(() => tmp.delete(recursive: true));

  Finder card(String title) => find.byWidgetPredicate(
    (w) => w is LocalPosterCard && w.title.title == title,
  );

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
    expect(find.byKey(const ValueKey('local-cat-film')), findsOneWidget);
    expect(find.byKey(const ValueKey('local-cat-series')), findsOneWidget);
    expect(card('Free Solo'), findsOneWidget);

    // Duas versões: pergunta qual (a melhor primeiro).
    await tester.tap(card('Free Solo'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('local-versao-1')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('local-versao-1')));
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
    await tester.tap(card('Dark'));
    await tester.pumpAndSettle();
    expect(find.text('Temporada 1'), findsOneWidget);
    expect(find.text('Temporada 2'), findsOneWidget);
    await tester.tap(find.text('Episódio 2'));
    await tester.pumpAndSettle();
    expect(entries, hasLength(3));
    expect(index, 1);
    expect(entries![2].title, contains('S02E01'));
  });

  testWidgets('tipos, filtros, adultos e correção à mão', (tester) async {
    for (final rel in [
      'disco/Cursos/Excel Avançado/Módulo 01 - Base/Aula 01 - Início.mp4',
      'disco/Cursos/Excel Avançado/Módulo 01 - Base/Aula 02 - Fórmulas.mp4',
      'disco/Cursos/Excel Avançado/Módulo 02 - Tabelas/Aula 01.mp4',
      'disco/Audiolivros/O Principezinho/01 - Capítulo 1.mp3',
      'disco/Audiolivros/O Principezinho/02 - Capítulo 2.mp3',
      'disco/Documentários/Our Planet (2019)/Our Planet (2019).mp4',
      'disco/XXX/Coisa (2020)/Coisa (2020).mp4',
    ]) {
      final f = File('${tmp.path}/$rel');
      f.parent.createSync(recursive: true);
      f.writeAsStringSync('x');
    }
    await tester.runAsync(() => lib.rescan());
    // O PIN vem do armazenamento seguro (canal da plataforma): fora do
    // relógio falso.
    await tester.runAsync(() => parentalControl.load());
    List<PlaylistEntry>? entries;
    await pump(tester, (e, i) => entries = e);

    expect(find.byKey(const ValueKey('local-cat-course')), findsOneWidget);
    expect(find.byKey(const ValueKey('local-cat-audiobook')), findsOneWidget);
    expect(find.byKey(const ValueKey('local-cat-documentary')), findsOneWidget);
    // Adulto não aparece em "Tudo".
    expect(card('Coisa'), findsNothing);

    // Cursos: módulos como separadores, aulas por ordem.
    await tester.tap(find.byKey(const ValueKey('local-cat-course')));
    await tester.pumpAndSettle();
    expect(find.text('1 títulos'), findsOneWidget);
    await tester.tap(card('Excel Avançado'));
    await tester.pumpAndSettle();
    expect(find.text('Módulo 01 - Base'), findsOneWidget);
    expect(find.text('Módulo 02 - Tabelas'), findsOneWidget);
    await tester.tap(find.byKey(const Key('local-ver-inicio')));
    await tester.pumpAndSettle();
    expect(entries, hasLength(3));
    expect(entries!.first.title, contains('Aula 01 - Início'));
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Pesquisa.
    await tester.tap(find.byKey(const Key('local-cat-tudo')));
    await tester.enterText(find.byKey(const Key('local-pesquisa')), 'planet');
    await tester.pumpAndSettle();
    expect(card('Our Planet'), findsOneWidget);
    expect(card('Dark'), findsNothing);
    await tester.tap(find.byKey(const Key('local-limpar-filtros')));
    await tester.pumpAndSettle();

    // Adultos: só pelo separador próprio (sem PIN definido, mostra logo).
    await tester.ensureVisible(find.byKey(const Key('local-cat-adultos')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('local-cat-adultos')));
    await tester.pumpAndSettle();
    expect(card('Coisa'), findsOneWidget);
    expect(card('Dark'), findsNothing);

    // Correção à mão: deixa de ser adulto.
    await tester.longPress(card('Coisa'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('local-titulo-adulto')));
    await settleIo(tester);
    expect(lib.catalog.adultTitles, isEmpty);
    await tester.ensureVisible(find.byKey(const Key('local-cat-tudo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('local-cat-tudo')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('local-cat-adultos')), findsNothing);
  });

  testWidgets('ferramentas: duplicados, arrumar nomes e legendas', (
    tester,
  ) async {
    await pump(tester, (_, _) {});
    Future<void> open(String item) async {
      await tester.tap(find.byKey(const Key('local-ferramentas')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(item)));
      await tester.pumpAndSettle();
    }

    await open('local-ferr-duplicados');
    // Free Solo tem 1080p e 4K: fica o 4K, sugere apagar o 1080p.
    expect(find.byKey(const Key('local-duplicados-resumo')), findsOneWidget);
    expect(find.byKey(const Key('local-apagar-0-0')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await open('local-ferr-nomes');
    expect(find.byKey(const Key('local-renomear')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await open('local-ferr-legendas');
    expect(find.byKey(const Key('local-legendas-resumo')), findsOneWidget);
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
    expect(chosen, isNotNull);
    expect(
      contextFor(chosen!).equals(chosen!, '${tmp.path}/disco/Filmes'),
      isTrue,
    );
  });
}
