import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/local_library.dart';

LocalFile f(
  String path, {
  int size = 1000,
  List<LocalSubtitle> subs = const [],
}) => LocalFile(
  path: path,
  size: size,
  modified: DateTime(2026),
  subtitles: subs,
);

void main() {
  group('nomes', () {
    test('título e ano de nomes arrumados e de "release"', () {
      var n = cleanName('Oppenheimer (2023)');
      expect(n.title, 'Oppenheimer');
      expect(n.year, 2023);
      n = cleanName('The.Matrix.1999.1080p.BluRay.x264-GRP');
      expect(n.title, 'The Matrix');
      expect(n.year, 1999);
      n = cleanName('1917 (2019)');
      expect(n.title, '1917');
      expect(n.year, 2019);
      n = cleanName('2012');
      expect(n.title, '2012');
      expect(n.year, isNull);
      n = cleanName('Dune Part Two 2160p WEB-DL');
      expect(n.title, 'Dune Part Two');
      expect(n.year, isNull);
    });

    test('IDs no nome', () {
      final n = cleanName('Free Solo (2018) [imdbid-tt7775622]');
      expect(n.title, 'Free Solo');
      expect(n.year, 2018);
      expect(n.ids['imdb'], 'tt7775622');
      expect(cleanName('Dark (2017) [tmdbid-70523]').ids['tmdb'], '70523');
    });

    test('episódios: S01E01, 1x01, duplos e pela pasta', () {
      var e = episodeOf('Dark S01E03 - Passado')!;
      expect((e.season, e.episode), (1, 3));
      e = episodeOf('dark.s02e10e11.720p')!;
      expect((e.season, e.episode, e.lastEpisode), (2, 10, 11));
      e = episodeOf('Friends 3x05')!;
      expect((e.season, e.episode), (3, 5));
      e = episodeOf('Episódio 7', folderSeason: 2)!;
      expect((e.season, e.episode), (2, 7));
      e = episodeOf('04 - O fim', folderSeason: 1)!;
      expect((e.season, e.episode), (1, 4));
      expect(episodeOf('The Matrix 1999 1080p'), isNull);
      expect(seasonOfFolder('Season 01'), 1);
      expect(seasonOfFolder('Temporada 2'), 2);
      expect(seasonOfFolder('S03'), 3);
      expect(seasonOfFolder('Specials'), 0);
      expect(seasonOfFolder('Extras'), isNull);
    });

    test('versões', () {
      expect(
        versionLabelOf(
          'Oppenheimer (2023) - 1080p',
          movieBase: 'Oppenheimer (2023)',
        ),
        '1080p',
      );
      expect(versionLabelOf('Movie.2021.2160p.WEB'), '4K');
      expect(versionLabelOf('Movie 2021'), isNull);
    });

    test('ficheiros que não contam', () {
      expect(isVideoFile(r'D:\Filmes\A (2020)\A (2020).mkv'), isTrue);
      expect(isVideoFile('/x/A-sample.mkv'), isFalse);
      expect(isVideoFile('/x/A.nfo'), isFalse);
      expect(isSkippedFolder('Extras'), isTrue);
      expect(isSkippedFolder(r'$RECYCLE.BIN'), isTrue);
      expect(isSkippedFolder('Dark (2017)'), isFalse);
    });
  });

  group('legendas', () {
    test('língua e etiquetas pelo nome', () {
      var s = parseSubtitle('a.srt', suffix: '.pt');
      expect(s.language, 'pt');
      expect(s.label, 'Português');
      s = parseSubtitle('a.srt', suffix: '.en.forced');
      expect((s.language, s.forced), ('en', true));
      expect(s.label, 'English (forçada)');
      s = parseSubtitle('a.srt', suffix: '.en.hi');
      expect((s.language, s.sdh), ('en', true));
      expect(parseSubtitle('a.srt', suffix: '.hi').language, 'hi');
      expect(parseSubtitle('a.srt', suffix: '.pt-BR').language, 'pt-BR');
      expect(parseSubtitle('a.srt', suffix: '2_English').language, 'en');
      s = parseSubtitle('a.srt', suffix: '.default.por');
      expect((s.language, s.isDefault), ('pt', true));
      expect(parseSubtitle('a.srt').label, 'Legenda');
    });

    test('ao lado, na pasta Subs e numa pasta de filme', () {
      const v = '/m/Dark S01E01.mkv';
      var subs = subtitlesForVideo(
        v,
        siblings: [
          v,
          '/m/Dark S01E01.pt.srt',
          '/m/Dark S01E02.pt.srt',
          '/m/Dark S01E01.en.forced.ass',
        ],
        subFolders: {
          'Subs': ['/m/Subs/Dark S01E01.es.srt'],
          'Dark S01E01': ['/m/Subs/Dark S01E01/3_French.srt'],
        },
        onlyVideo: false,
      );
      expect(
        subs.map((s) => s.language),
        containsAll(['pt', 'en', 'es', 'fr']),
      );
      expect(subs, hasLength(4));

      subs = subtitlesForVideo(
        '/f/Filme (2020)/Filme.2020.1080p.mkv',
        siblings: ['/f/Filme (2020)/legenda portugues.srt'],
        subFolders: const {},
        onlyVideo: true,
      );
      expect(subs.single.language, 'pt');
    });
  });

  group('catálogo', () {
    test('filmes, versões, séries e documentários (Windows)', () {
      final catalog = LocalCatalog();
      addToCatalog(
        catalog,
        sourceId: 'd',
        root: r'D:\',
        kind: LocalKind.auto,
        files: [
          f(
            r'D:\Filmes\Oppenheimer (2023)\Oppenheimer (2023) - 1080p.mkv',
            size: 10,
          ),
          f(
            r'D:\Filmes\Oppenheimer (2023)\Oppenheimer (2023) - 4K.mkv',
            size: 50,
          ),
          f(r'D:\Filmes\The.Matrix.1999.1080p.BluRay.x264.mkv'),
          f(r'D:\Séries\Dark (2017)\Season 01\Dark S01E02.mkv'),
          f(r'D:\Séries\Dark (2017)\Season 01\Dark S01E01.mkv'),
          f(r'D:\Séries\Dark (2017)\Season 00\Dark S00E01.mkv'),
          f(r'D:\Séries\Dark (2017)\Season 02\Dark S02E01.mkv'),
          f(r'D:\Séries\Friends\Friends 1x01.avi'),
          f(r'D:\Documentários\Free Solo (2018)\Free Solo (2018).mp4'),
          f(
            r'D:\Documentários\Planeta Terra II (2016)\Season 01\Planeta Terra II S01E01.mkv',
          ),
        ],
      );
      sortCatalog(catalog);
      expect(catalog.films.map((m) => m.displayTitle), [
        'Oppenheimer (2023)',
        'The Matrix (1999)',
      ]);
      final opp = catalog.films.first;
      expect(opp.versions.map((v) => v.label), ['4K', '1080p']);
      expect(catalog.series.map((s) => s.displayTitle), [
        'Dark (2017)',
        'Friends',
      ]);
      final dark = catalog.series.first;
      expect(dark.seasons, [1, 2, 0]);
      expect(dark.ordered.map((e) => e.code), [
        'S01E01',
        'S01E02',
        'S02E01',
        'S00E01',
      ]);
      expect(catalog.documentaryFilms.single.title, 'Free Solo');
      expect(catalog.documentarySeries.single.title, 'Planeta Terra II');
      expect(catalog.videoCount, 10);
    });

    test('pasta de série escolhida sem pastas de temporada', () {
      final catalog = LocalCatalog();
      addToCatalog(
        catalog,
        sourceId: 's',
        root: '/storage/ABCD-1234/Breaking Bad',
        kind: LocalKind.series,
        files: [
          f('/storage/ABCD-1234/Breaking Bad/Breaking.Bad.S01E01.720p.mkv'),
          f('/storage/ABCD-1234/Breaking Bad/Breaking.Bad.S01E02.720p.mkv'),
        ],
      );
      final show = catalog.shows.single;
      expect(show.title, 'Breaking Bad');
      expect(show.episodes, hasLength(2));
    });

    test('pen com filmes soltos marcados como Filmes', () {
      final catalog = LocalCatalog();
      addToCatalog(
        catalog,
        sourceId: 'p',
        root: '/media/pen',
        kind: LocalKind.movies,
        files: [f('/media/pen/Ep S01E01 Mistério.mkv')],
      );
      expect(catalog.movies, hasLength(1));
      expect(catalog.shows, isEmpty);
    });
  });

  group('biblioteca no disco', () {
    late Directory tmp;
    setUp(() async => tmp = await Directory.systemTemp.createTemp('local_lib'));
    tearDown(() => tmp.delete(recursive: true));

    Future<void> touch(String rel) async {
      final file = File('${tmp.path}/$rel');
      await file.parent.create(recursive: true);
      await file.writeAsString('x');
    }

    test('varre, guarda, marca disco retirado e volta a abrir', () async {
      final media = Directory('${tmp.path}/disco')..createSync();
      await touch('disco/Filmes/Free Solo (2018)/Free Solo (2018).mp4');
      await touch('disco/Filmes/Free Solo (2018)/Free Solo (2018).pt.srt');
      await touch('disco/Filmes/Free Solo (2018)/Extras/Making of.mp4');
      await touch('disco/Séries/Dark/Season 01/Dark S01E01.mkv');
      await touch('disco/Séries/Dark/Season 01/Subs/Dark S01E01.en.srt');
      await touch('disco/notas.txt');
      final data = Directory('${tmp.path}/dados')..createSync();

      final lib = LocalLibrary(directory: () async => data);
      await lib.addSource(media.path, LocalKind.auto);
      expect(lib.catalog.films.single.title, 'Free Solo');
      expect(lib.catalog.series.single.title, 'Dark');
      final movie = lib.catalog.films.single.versions.single.path;
      expect(lib.subtitlesFor(movie).single.language, 'pt');
      final ep = lib.catalog.series.single.episodes.single.video.path;
      expect(lib.subtitlesFor(ep).single.language, 'en');
      expect(lib.videosIn(lib.sources.single.id), 2);

      // Outra sessão: abre do índice guardado, sem varrer.
      final again = LocalLibrary(directory: () async => data);
      await again.load();
      expect(again.catalog.videoCount, 2);

      // Disco retirado: fica indisponível e sai do catálogo.
      media.renameSync('${tmp.path}/fora');
      await again.refreshAvailability();
      expect(again.isAvailable(again.sources.single.id), isFalse);
      expect(again.catalog.isEmpty, isTrue);

      await again.removeSource(again.sources.single.id);
      expect(again.sources, isEmpty);
    });

    test('ficheiro solto como fonte', () async {
      await touch('Filme.2020.1080p.mkv');
      await touch('Filme.2020.1080p.pt.srt');
      final lib = LocalLibrary(directory: () async => tmp);
      await lib.addSource('${tmp.path}/Filme.2020.1080p.mkv', LocalKind.auto);
      final m = lib.catalog.films.single;
      expect(m.displayTitle, 'Filme (2020)');
      expect(lib.subtitlesFor(m.versions.single.path).single.language, 'pt');
    });
  });
}
