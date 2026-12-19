import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/local_library.dart';
import 'package:global_iptv/core/local_metadata.dart';
import 'package:global_iptv/core/video_probe.dart';

LocalFile f(String path, {int size = 1000}) =>
    LocalFile(path: path, size: size, modified: DateTime(2026));

LocalCatalog build(
  String root,
  List<String> rel, {
  LocalKind kind = LocalKind.auto,
}) {
  final catalog = LocalCatalog();
  addToCatalog(
    catalog,
    sourceId: 's',
    root: root,
    kind: kind,
    files: [for (final r in rel) f('$root\\$r')],
  );
  sortCatalog(catalog);
  return catalog;
}

/// Casos tirados de um disco real (nomes alterados só onde era preciso).
void main() {
  group('nomes reais', () {
    test('YTS, etiquetas, cópias, maiúsculas e sites', () {
      var n = cleanName(
        'The Wild Robot (2024) [1080p] [WEBRip] [5.1] [YTS.MX]',
      );
      expect(n.title, 'The Wild Robot');
      expect(n.year, 2024);
      n = cleanName('Anastasia 1997 ‧ Musical-Infantil ‧ 1h 34m');
      expect(n.title, 'Anastasia');
      expect(n.year, 1997);
      expect(n.tags, ['Musical-Infantil']);
      expect(genresIn(n.tags.single), {'Musical', 'Infantil'});
      expect(cleanName('Algorithm - Libreflix').title, 'Algorithm');
      expect(
        cleanName('REVAMP THE UNDEAD STORY(1)').title,
        'Revamp The Undead Story',
      );
      expect(cleanName('Alien꞉ Earth (2025)').title, 'Alien: Earth');
      expect(
        cleanName('Title.2023.720p.WEBRip.x264.AAC-[YTS.MX]').title,
        'Title',
      );
    });

    test('qualidade pelo nome', () {
      var q = qualityOfName('Dune.Part.Two.2024.2160p.UHD.BluRay.x265.HDR10');
      expect(q.resolution, VideoResolution.uhd);
      expect(q.hdr, isTrue);
      expect(q.codec, 'HEVC');
      expect(q.source, 'BluRay');
      expect(q.label, '4K HDR');
      q = qualityOfName('Show S01E01 1080p WEB-DL DDP5.1 DV');
      expect(q.resolution, VideoResolution.fullHd);
      expect(q.dolbyVision, isTrue);
      expect(qualityOfName('Filme.2020.HDCAM').source, 'CAM');
      expect(qualityOfName('Anastasia 1997').isEmpty, isTrue);
      expect(VideoResolution.ofSize(1920, 800), VideoResolution.fullHd);
      expect(VideoResolution.ofSize(3840, 1600), VideoResolution.uhd);
      expect(VideoResolution.ofSize(1280, 536), VideoResolution.hd);
      expect(VideoResolution.ofSize(720, 480), VideoResolution.sd);
    });

    test('legendas com códigos de 3 letras e nomes', () {
      expect(
        parseSubtitle('x', suffix: 'Brazilian (Forced).por').language,
        'pt-BR',
      );
      expect(
        parseSubtitle('x', suffix: 'Brazilian (Forced).por').forced,
        isTrue,
      );
      final c = parseSubtitle('x', suffix: 'Canadian (SDH).fre.HI');
      expect(c.language, 'fr');
      expect(c.sdh, isTrue);
      expect(parseSubtitle('x', suffix: 'Latin American.spa').language, 'es');
      for (final (code, lang) in [
        ('dan', 'da'),
        ('tha', 'th'),
        ('hrv', 'hr'),
        ('cze', 'cs'),
        ('ind', 'id'),
        ('hun', 'hu'),
        ('fin', 'fi'),
        ('fil', 'fil'),
        ('may', 'ms'),
        ('tam', 'ta'),
        ('swe', 'sv'),
        ('ukr', 'uk'),
        ('mal', 'ml'),
        ('nld', 'nl'),
      ]) {
        expect(
          parseSubtitle('x', suffix: '.$code').language,
          lang,
          reason: code,
        );
      }
    });
  });

  group('catálogo real', () {
    test('séries com temporada no nome da pasta e EP.N com partes', () {
      final c = build(r'G:\FILMES', [
        r'Alien꞉ Earth (2025) S01 (1080p DSNP WEB-DL x265 HEVC 10bit DDP 5.1 Vyndros)\Alien꞉ Earth (2025) - S01E01 - Neverland (1080p DSNP WEB-DL x265 Vyndros).mkv',
        r'Alien꞉ Earth (2025) S01 (1080p DSNP WEB-DL x265 HEVC 10bit DDP 5.1 Vyndros)\Alien꞉ Earth (2025) - S01E02 - Mr. October (1080p DSNP WEB-DL x265 Vyndros).mkv',
        r'Nova pasta\Paradise Season 1 Mp4 1080p\Paradise S01E01.mp4',
        r'Nova pasta\Paradise Season 1 Mp4 1080p\Paradise S01E02.mp4',
        r'REVAMP THE UNDEAD STORY(1)\[Eng Sub] REVAMP THE UNDEAD STORY  EP.1 [14].mp4',
        r'REVAMP THE UNDEAD STORY(1)\[Eng Sub] REVAMP THE UNDEAD STORY  EP.1 [24].mp4',
        r'REVAMP THE UNDEAD STORY(1)\[Eng Sub] REVAMP THE UNDEAD STORY  EP.2 [14].mp4',
        r'REVAMP THE UNDEAD STORY(1)\[Eng Sub] REVAMP THE UNDEAD STORY SPECIAL.mp4',
      ]);
      expect(c.movies, isEmpty);
      final titles = {for (final s in c.shows) s.title: s};
      expect(
        titles.keys,
        containsAll(['Alien: Earth', 'Paradise', 'Revamp The Undead Story']),
      );
      final alien = titles['Alien: Earth']!;
      expect(alien.year, 2025);
      expect(alien.ordered.first.title, 'Neverland');
      expect(alien.quality.resolution, VideoResolution.fullHd);
      expect(alien.quality.codec, 'HEVC');
      final revamp = titles['Revamp The Undead Story']!;
      expect(revamp.seasons, [1, 0]);
      final eps = revamp.ordered;
      expect(
        [for (final e in eps) '${e.season}.${e.episode}.${e.part}'],
        ['1.1.1', '1.1.2', '1.2.1', '0.0.null'],
      );
      expect(eps.first.parts, 4);
    });

    test('trailers e amostras ficam de fora', () {
      expect(isVideoFile(r'G:\X\[Official Trailer] REVAMP.mp4'), isFalse);
      expect(isVideoFile(r'G:\X\REVAMP ตัวอย่าง EP1.mp4'), isFalse);
      expect(isVideoFile(r'G:\X\movie-sample.mkv'), isFalse);
      expect(isMediaFile(r'G:\Livros\cap 1.m4b'), isTrue);
    });

    test('coleções, géneros e documentários', () {
      final c = build(r'G:\FILMES', [
        r'FILMES 2024\Nova pasta\The Wild Robot (2024) [1080p] [WEBRip] [5.1] [YTS.MX]\The.Wild.Robot.2024.1080p.WEBRip.x264.AAC5.1-[YTS.MX].mp4',
        r'FILMES CLASSICOS\TECNOLOGIAS\Algorithm - Libreflix.MKV',
        r'Infantil\Anastasia 1997 ‧ Musical-Infantil ‧ 1h 34m.mp4',
        r'Documentários\Free Solo (2018)\Free Solo (2018).mp4',
        r'Our.Planet.2019.1080p.NF.WEB-DL.mkv',
        r'National Geographic - Inside the Lab.mp4',
      ]);
      final byTitle = {for (final t in c.titles) t.title: t};
      final robot = byTitle['The Wild Robot']!;
      expect(robot.collections, {'Filmes 2024'});
      expect(robot.quality.label, '1080p');
      expect(byTitle['Algorithm']!.collections, {
        'Filmes Classicos',
        'Tecnologias',
      });
      expect(
        byTitle['Anastasia']!.genres,
        containsAll(['Musical', 'Infantil']),
      );
      expect(byTitle['Free Solo']!.category, LocalCategory.documentary);
      expect(byTitle['Free Solo']!.documentaryByFolder, isTrue);
      expect(byTitle['Our Planet']!.category, LocalCategory.documentary);
      expect(
        byTitle['National Geographic - Inside the Lab']!.category,
        LocalCategory.documentary,
      );
      expect(robot.category, LocalCategory.film);
    });

    test('adultos pela pasta, pelo tipo da fonte e corrigidos à mão', () {
      final c = build(r'G:\FILMES', [
        r'Porn\cena (2020).mp4',
        r'Coisas\XXX\outra.mp4',
        r'Filmes\Normal (2020).mp4',
      ]);
      expect(c.adultTitles, hasLength(2));
      expect(c.films.map((m) => m.title), ['Normal']);
      expect(c.inCategory(LocalCategory.film, adult: true), hasLength(3));
      c.applyOverrides({
        c.adultTitles.first.key: const TitleOverride(adult: false),
        c.films.first.key: const TitleOverride(
          category: LocalCategory.documentary,
        ),
      });
      expect(c.adultTitles, hasLength(1));
      expect(c.documentaryFilms.single.title, 'Normal');
      final all = build(r'E:\', [
        r'qualquer (2020).mp4',
      ], kind: LocalKind.adult);
      expect(all.adultTitles, hasLength(1));
    });

    test('cursos: pasta de cursos, módulos e aulas por ordem natural', () {
      final c = build(r'D:\Estudo', [
        r'Cursos\Python do Zero\Módulo 2 - Funções\Aula 10 - Lambdas.mp4',
        r'Cursos\Python do Zero\Módulo 2 - Funções\Aula 2 - Def.mp4',
        r'Cursos\Python do Zero\Módulo 1 - Base\Aula 1 - Olá.mp4',
        r'Curso de Excel\01 - Introdução.mp4',
        r'Curso de Excel\02 - Fórmulas.mp4',
        r'Marketing\Section 1\Lesson 1.mp4',
        r'Marketing\Section 1\Lesson 2.mp4',
      ]);
      expect(c.movies, isEmpty);
      final courses = {for (final s in c.shows) s.title: s};
      expect(
        courses.keys,
        containsAll(['Python do Zero', 'Curso de Excel', 'Marketing']),
      );
      final py = courses['Python do Zero']!;
      expect(py.category, LocalCategory.course);
      expect(py.seasonNames, {1: 'Módulo 1 - Base', 2: 'Módulo 2 - Funções'});
      expect(
        [for (final e in py.ordered) e.title],
        ['Aula 1 - Olá', 'Aula 2 - Def', 'Aula 10 - Lambdas'],
      );
      expect(courses['Curso de Excel']!.ordered.first.title, '01 - Introdução');
    });

    test('audiolivros e música', () {
      final c = build(r'E:\', [
        r'Audiolivros\O Principezinho\02 - Capítulo 2.mp3',
        r'Audiolivros\O Principezinho\01 - Capítulo 1.mp3',
        r'Audiolivros\Livro Longo\CD1\01.mp3',
        r'Audiolivros\Livro Longo\CD2\01.mp3',
        r'Música\Álbum X\01 - Faixa.flac',
      ]);
      final byTitle = {for (final s in c.shows) s.title: s};
      final book = byTitle['O Principezinho']!;
      expect(book.category, LocalCategory.audiobook);
      expect(book.ordered.first.title, '01 - Capítulo 1');
      expect(byTitle['Livro Longo']!.seasons, [1, 2]);
      expect(byTitle['Livro Longo']!.seasonNames[2], 'CD2');
      expect(byTitle['Álbum X']!.category, LocalCategory.music);
    });

    test('capas ao lado do vídeo e da pasta', () {
      expect(
        posterForVideo(
          r'G:\F\Filme (2020).mkv',
          images: [r'G:\F\fanart.jpg', r'G:\F\Filme (2020)-poster.jpg'],
          onlyVideo: true,
        ),
        r'G:\F\Filme (2020)-poster.jpg',
      );
      expect(
        posterForVideo(
          r'G:\F\a.mkv',
          images: [r'G:\F\folder.jpg', r'G:\F\x.png'],
          onlyVideo: false,
        ),
        r'G:\F\folder.jpg',
      );
      expect(
        posterForVideo(
          r'G:\F\a.mkv',
          images: [r'G:\F\capa do filme.jpg'],
          onlyVideo: true,
        ),
        r'G:\F\capa do filme.jpg',
      );
      expect(
        posterForVideo(
          r'G:\F\a.mkv',
          images: [r'G:\F\x.jpg', r'G:\F\y.jpg'],
          onlyVideo: true,
        ),
        isNull,
      );
    });
  });

  group('leitura do ficheiro', () {
    test('MP4: tamanho da imagem, codec e duração', () {
      Uint8List box(String type, List<int> body) {
        final b = BytesBuilder()
          ..add(
            (ByteData(4)..setUint32(0, body.length + 8)).buffer.asUint8List(),
          )
          ..add(type.codeUnits)
          ..add(body);
        return b.toBytes();
      }

      final mvhd = ByteData(100)
        ..setUint32(12, 1000)
        ..setUint32(16, 7200 * 1000);
      final tkhd = ByteData(84)
        ..setUint32(76, 1920 << 16)
        ..setUint32(80, 800 << 16);
      final hvc1 = box('hvc1', List.filled(78, 0));
      final stsd = box('stsd', [...List.filled(8, 0), ...hvc1]);
      final moov = [
        ...box('mvhd', mvhd.buffer.asUint8List()),
        ...box('trak', [
          ...box('tkhd', tkhd.buffer.asUint8List()),
          ...box('mdia', box('minf', box('stbl', stsd))),
        ]),
      ];
      final r = parseMoov(Uint8List.fromList(moov))!;
      expect(r.quality.width, 1920);
      expect(r.quality.height, 800);
      expect(r.quality.resolution, VideoResolution.fullHd);
      expect(r.quality.codec, 'HEVC');
      expect(r.duration, const Duration(hours: 2));
    });

    test('MKV: faixa de vídeo 4K HDR', () {
      List<int> el(List<int> id, List<int> body) => [
        ...id,
        0x01, // tamanho com 8 bytes
        ...(ByteData(
          8,
        )..setUint64(0, body.length)).buffer.asUint8List().sublist(1),
        ...body,
      ];
      List<int> fixSize(List<int> id, List<int> body) {
        final size = body.length;
        return [...id, 0x40 | (size >> 8), size & 0xff, ...body];
      }

      final video = fixSize(
        [0xE0],
        [
          ...fixSize([0xB0], [0x0F, 0x00]),
          ...fixSize([0xBA], [0x08, 0x70]),
          ...fixSize([0x55, 0xB0], fixSize([0x55, 0xBA], [16])),
        ],
      );
      final entry = fixSize(
        [0xAE],
        [
          ...fixSize([0x83], [1]),
          ...fixSize([0x86], 'V_MPEGH/ISO/HEVC'.codeUnits),
          ...video,
        ],
      );
      final tracks = fixSize([0x16, 0x54, 0xAE, 0x6B], entry);
      final data = [
        ...fixSize(
          [0x1A, 0x45, 0xDF, 0xA3],
          [0x42, 0x82, 0x84, ...'webm'.codeUnits],
        ),
        ...el([0x18, 0x53, 0x80, 0x67], tracks),
      ];
      final r = parseMkv(Uint8List.fromList(data))!;
      expect(r.quality.width, 3840);
      expect(r.quality.height, 2160);
      expect(r.quality.label, '4K HDR');
      expect(r.quality.codec, 'HEVC');
    });

    test('ficheiro que não é vídeo não rebenta', () async {
      final tmp = await Directory.systemTemp.createTemp('probe');
      addTearDown(() => tmp.delete(recursive: true));
      final file = File('${tmp.path}/x.mkv')..writeAsStringSync('nada');
      expect(await probeVideo(file.path), isNull);
    });
  });

  test('TMDB: capa, géneros e documentário', () {
    final t = LocalMovie(
      key: 'k',
      title: 'Free Solo',
      year: 2018,
      category: LocalCategory.film,
      sourceId: 's',
    )..versions.add(LocalVideo(f(r'G:\a.mp4')));
    LocalMetadata.applyInfo(
      t,
      const TmdbInfo(id: 1, poster: '/p.jpg', genres: [99, 36], rating: 7.9),
    );
    expect(t.category, LocalCategory.documentary);
    expect(t.cover, 'https://image.tmdb.org/t/p/w342/p.jpg');
    expect(t.genres, {'Documentário', 'História'});
    // Documentário por nome (não por pasta): o TMDB pode desfazer.
    final d = LocalMovie(
      key: 'd',
      title: 'A História de Nós',
      category: LocalCategory.documentary,
      sourceId: 's',
    )..versions.add(LocalVideo(f(r'G:\b.mp4')));
    LocalMetadata.applyInfo(d, const TmdbInfo(id: 2, genres: [10749]));
    expect(d.category, LocalCategory.film);
    expect(LocalMetadata.eligible(d..adult = true), isFalse);
  });
}
