import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/local_library.dart';
import 'package:global_iptv/core/local_metadata.dart';
import 'package:global_iptv/core/local_thumbs.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/core/profile_scope.dart';
import 'package:global_iptv/tv/local_tools.dart';

void main() {
  late Directory tmp;
  late Directory data;
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('local_tools');
    data = Directory('${tmp.path}/dados')..createSync();
  });
  tearDown(() => tmp.delete(recursive: true));

  void touch(String rel, {int size = 1}) {
    final file = File('${tmp.path}/$rel');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(List.filled(size, 1));
  }

  Future<LocalLibrary> library() async {
    final lib = LocalLibrary(directory: () async => data)..probeFiles = false;
    await lib.addSource('${tmp.path}/disco', LocalKind.auto);
    return lib;
  }

  PlaylistEntry entry(String path) =>
      PlaylistEntry(title: 'x', url: Uri.file(path));

  test(
    'histórico antigo com separadores diferentes mantém o mais recente e cada perfil',
    () async {
      addTearDown(() => activeProfileId = 'default');
      final file = File(
        '${data.path}${Platform.pathSeparator}local_library.json',
      );
      await file.writeAsString(
        jsonEncode({
          'watch': {
            r'w|C:/Videos/Filme.mp4': {'pos': 40, 'dur': 100, 'at': 100},
            r'w|c:\videos\filme.mp4': {'pos': 60, 'dur': 100, 'at': 200},
            r'w@outro|C:/Videos/Filme.mp4': {'pos': 20, 'dur': 100, 'at': 150},
          },
        }),
      );
      final lib = LocalLibrary(directory: () async => data);
      await lib.load();
      expect(lib.watchOf(r'C:\Videos\Filme.mp4')?.position.inSeconds, 60);
      activeProfileId = 'outro';
      expect(lib.watchOf('C:/Videos/Filme.mp4')?.position.inSeconds, 20);
      activeProfileId = 'default';
    },
  );

  test('continuar a ver, vistos e próximo episódio', () async {
    touch('disco/Filmes/Free Solo (2018)/Free Solo (2018).mp4');
    touch('disco/Séries/Dark/Season 01/Dark S01E01.mkv');
    touch('disco/Séries/Dark/Season 01/Dark S01E02.mkv');
    touch('disco/Séries/Dark/Season 01/Dark S01E03.mkv');
    final lib = await library();
    final movie = lib.catalog.films.single;
    final dark = lib.catalog.series.single;
    final eps = dark.ordered;

    // Menos de 20 s não conta.
    lib.recordWatch(
      entry(movie.versions.single.path),
      const Duration(seconds: 5),
      const Duration(minutes: 90),
    );
    expect(lib.progressOf(movie), 0);
    lib.recordWatch(
      entry(movie.versions.single.path),
      const Duration(minutes: 45),
      const Duration(minutes: 90),
    );
    expect(lib.progressOf(movie), closeTo(0.5, 0.01));
    expect(lib.continueWatching(lib.catalog.titles), [movie]);

    // Episódio 1 visto até ao fim (92%) → próximo é o 2.
    lib.recordWatch(
      entry(eps[0].video.path),
      const Duration(minutes: 47),
      const Duration(minutes: 50),
    );
    expect(lib.watched(eps[0].video.path), isTrue);
    expect(lib.nextUp(dark), eps[1]);
    expect(lib.continueWatching(lib.catalog.titles).first, dark);

    await lib.setWatched([for (final e in eps) e.video.path], true);
    expect(lib.nextUp(dark), isNull);
    expect(lib.progressOf(dark), 1);
    expect(lib.continueWatching(lib.catalog.titles), [movie]);

    // Guardado no índice: outra sessão vê o mesmo.
    await lib.setWatched([eps[2].video.path], false);
    final again = LocalLibrary(directory: () async => data);
    await again.load();
    expect(again.watched(eps[0].video.path), isTrue);
    expect(again.watched(eps[2].video.path), isFalse);
    expect(again.watchOf(movie.versions.single.path)?.position.inMinutes, 45);
  });

  test('"Por rever" e regra para a pasta inteira', () async {
    touch('disco/Filmes/Free Solo (2018)/Free Solo (2018).mp4');
    touch('disco/Coisas/xy.mp4');
    touch('disco/Coisas/Planeta Azul.mp4');
    final lib = await library();
    final xy = lib.catalog.titles.firstWhere((t) => t.title == 'xy');
    expect(xy.needsReview, isTrue);
    final solo = lib.catalog.titles.firstWhere((t) => t.title == 'Free Solo');
    expect(solo.needsReview, isFalse);

    await lib.markReviewed(xy.key);
    expect(lib.catalog.byKey(xy.key)!.needsReview, isFalse);

    final folder = '${tmp.path}/disco/Coisas';
    expect(
      lib
          .foldersOf(xy.videos.single.path)
          .any((p) => contextFor(p).equals(p, folder)),
      isTrue,
    );
    await lib.setFolderRule(
      folder,
      const TitleOverride(category: LocalCategory.documentary),
    );
    for (final t in lib.catalog.titles) {
      final inside = contextFor(
        t.videos.single.path,
      ).isWithin(folder, t.videos.single.path);
      expect(t.documentary, inside, reason: t.title);
    }
    // Fica guardada e um título novo na pasta também segue a regra.
    touch('disco/Coisas/Oceanos.mp4');
    final again = LocalLibrary(directory: () async => data)..probeFiles = false;
    await again.rescan();
    expect(
      again.catalog.titles.firstWhere((t) => t.title == 'Oceanos').documentary,
      isTrue,
    );
    await again.setFolderRule(folder, null);
    expect(again.catalog.titles.where((t) => t.documentary), isEmpty);
  });

  test('novidades: só o que apareceu desde a última leitura', () async {
    touch('disco/Filmes/Free Solo (2018)/Free Solo (2018).mp4');
    final lib = await library();
    expect(lib.news.value, isNull);
    touch('disco/Filmes/Dune (2021)/Dune (2021).mkv');
    touch('disco/Filmes/Heat (1995)/Heat (1995).mkv');
    touch('disco/Séries/Dark/Season 01/Dark S01E01.mkv');
    await lib.rescan();
    final news = lib.news.value!;
    expect(news.counts[LocalCategory.film], 2);
    expect(news.counts[LocalCategory.series], 1);
    expect(news.total, 3);
  });

  test('duplicados: fica a melhor versão, o resto pode sair', () async {
    touch('disco/Dune (2021)/Dune.2021.720p.mkv', size: 700);
    touch('disco/Dune (2021)/Dune.2021.2160p.HDR.mkv', size: 2000);
    touch('disco/Dune (2021)/Dune.2021.720p.pt.srt');
    touch('disco/Dark/Dark S01E01.mkv', size: 50);
    touch('disco/Dark/Dark.S01E01.1080p.mkv', size: 80);
    touch('disco/Dark/Dark S01E02.mkv', size: 50);
    final lib = await library();
    final groups = findDuplicates(lib.catalog);
    expect(groups, hasLength(2));
    final dune = groups.firstWhere((g) => g.title.title == 'Dune');
    expect(dune.keep.path, endsWith('2160p.HDR.mkv'));
    expect(dune.extra.single.path, endsWith('720p.mkv'));
    expect(dune.extraBytes, 700);

    final freed = await lib.deleteVideo(dune.extra.single.path);
    expect(freed, 701); // vídeo + legenda com o mesmo nome
    expect(
      File('${tmp.path}/disco/Dune (2021)/Dune.2021.720p.pt.srt').existsSync(),
      isFalse,
    );
    expect(findDuplicates(lib.catalog), hasLength(1));
  });

  test('arrumar nomes: Título (Ano), legendas acompanham', () async {
    touch(
      'disco/The.Matrix.1999.1080p.BluRay/The.Matrix.1999.1080p.BluRay.mkv',
    );
    touch(
      'disco/The.Matrix.1999.1080p.BluRay/The.Matrix.1999.1080p.BluRay.pt.srt',
    );
    touch('disco/Heat (1995)/Heat (1995).mkv');
    touch('disco/Soltos/Alien.1979.mkv');
    touch('disco/Soltos/Aliens.1986.mkv');
    final lib = await library();
    final plans = lib.renamePlans();
    final titles = {for (final p in plans) p.title.title};
    expect(titles, {'The Matrix', 'Alien', 'Aliens'});
    final matrix = plans.firstWhere((p) => p.title.title == 'The Matrix');
    // Ficheiro, legenda e a pasta (só tem este filme).
    expect(matrix.steps.where((s) => s.isFolder), hasLength(1));
    final alien = plans.firstWhere((p) => p.title.title == 'Alien');
    expect(alien.steps.where((s) => s.isFolder), isEmpty);

    final failed = await lib.applyRenames([for (final p in plans) ...p.steps]);
    expect(failed, isEmpty);
    expect(
      File(
        '${tmp.path}/disco/The Matrix (1999)/The Matrix (1999).mkv',
      ).existsSync(),
      isTrue,
    );
    expect(
      File(
        '${tmp.path}/disco/The Matrix (1999)/The Matrix (1999).pt.srt',
      ).existsSync(),
      isTrue,
    );
    expect(
      File('${tmp.path}/disco/Soltos/Alien (1979).mkv').existsSync(),
      isTrue,
    );
    expect(lib.renamePlans(), isEmpty);
    expect(
      safeFileName('Missão: Impossível? (1996). '),
      'Missão - Impossível (1996)',
    );
  });

  test('legendas em falta na língua escolhida', () async {
    touch('disco/Heat (1995)/Heat (1995).mkv');
    touch('disco/Heat (1995)/Heat (1995).pt.srt');
    touch('disco/Dune (2021)/Dune (2021).mkv');
    touch('disco/Dune (2021)/Dune (2021).en.srt');
    touch('disco/Dark/Dark S01E01.mkv');
    final lib = await library();
    final missing = missingSubtitles(lib.catalog);
    expect({for (final m in missing) m.title.title}, {'Dune', 'Dark'});
    expect(missingSubtitles(lib.catalog, wanted: ['en']), hasLength(2));
    expect(subtitleCode('pt-BR'), 'pt-BR');
    expect(subtitleCode('pob'), 'pt-BR');
    expect(subtitleCode('pt-PT'), 'pt');
    expect(subtitleCode('en_US'), 'en');
  });

  test('TMDB: candidatos com o ano do nome primeiro', () async {
    final meta = LocalMetadata(
      directory: () async => data,
      apiKey: () => 'k',
      language: () => 'pt-PT',
      http: (url) async => '''{"results":[
        {"media_type":"movie","id":1,"title":"Dune","release_date":"1984-12-14"},
        {"media_type":"person","id":9,"name":"X"},
        {"media_type":"tv","id":2,"name":"Dune: Prophecy","first_air_date":"2024-11-17"},
        {"media_type":"movie","id":3,"title":"Dune","release_date":"2021-09-15"}
      ]}''',
    );
    final c = await meta.candidates('Dune', year: 2021);
    expect([for (final x in c) x.$1.year], [2021, 1984, 2024]);
    expect(c.last.$3, isTrue);
  });

  test('miniaturas: tiradas uma vez e ligadas aos títulos sem capa', () async {
    touch('disco/Heat (1995)/Heat (1995).mkv');
    touch('disco/Heat (1995)/poster.jpg');
    touch('disco/Coisas/Viagem.mp4');
    touch('disco/Dark/Dark S01E01.mkv');
    touch('disco/Dark/Dark S01E02.mkv');
    final calls = <String>[];
    final thumbs = LocalThumbs(
      directory: Directory('${tmp.path}/thumbs'),
      grabber: (path, at) async {
        calls.add(path);
        return Uint8List.fromList(List.filled(7000, 1));
      },
    );
    final lib = LocalLibrary(directory: () async => data, thumbs: thumbs)
      ..probeFiles = false
      ..autoThumbs = true;
    await lib.addSource('${tmp.path}/disco', LocalKind.auto);
    await lib.makeThumbs();
    // Heat tem capa: não se tira nada dele.
    expect(calls.any((c) => c.contains('Heat')), isFalse);
    final viagem = lib.catalog.titles.firstWhere((t) => t.title == 'Viagem');
    expect(viagem.cover, viagem.thumb);
    expect(File(viagem.thumb!).existsSync(), isTrue);
    final dark = lib.catalog.series.single;
    expect(dark.thumb, isNotNull);

    final before = calls.length;
    await lib.makeEpisodeThumbs(dark, [for (final e in dark.ordered) e.video]);
    expect(calls.length, before + 1); // só o 2.º episódio faltava
    expect(lib.thumbOf(dark, dark.ordered.last.video), isNotNull);

    // Outra sessão: lê a cache, não volta a tirar.
    final again = LocalThumbs(
      directory: Directory('${tmp.path}/thumbs'),
      grabber: (path, at) async => fail('não devia tirar de novo'),
    );
    await again.load();
    expect(again.pathOf(viagem.videos.single.file), viagem.thumb);
  });

  test('miniaturas: nunca de conteúdo adulto', () async {
    touch('disco/Adultos/Clip.mp4');
    final thumbs = LocalThumbs(
      directory: Directory('${tmp.path}/thumbs'),
      grabber: (path, at) async => fail('não devia tirar'),
    );
    final lib = LocalLibrary(directory: () async => data, thumbs: thumbs)
      ..probeFiles = false
      ..autoThumbs = true;
    await lib.addSource('${tmp.path}/disco', LocalKind.auto);
    final t = lib.catalog.titles.single;
    expect(t.adult, isTrue);
    await lib.makeThumbs();
    await lib.makeEpisodeThumbs(t, t.videos);
    expect(t.thumb, isNull);
  });
}
