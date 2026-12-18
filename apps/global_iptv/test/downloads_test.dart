import 'dart:async';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/downloads.dart';
import 'package:global_iptv/core/m3u.dart';

void main() {
  late HttpServer server;
  late Directory dir;
  final body = List<int>.generate(200000, (i) => i % 251);
  var cutFirst = true;
  var requests = <String?>[];

  setUp(() async {
    HttpOverrides.global = null;
    FlutterSecureStorage.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('gi_dl');
    requests = [];
    cutFirst = true;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final range = request.headers.value(HttpHeaders.rangeHeader);
      requests.add(range);
      if (request.uri.path.startsWith('/live/')) {
        // Canal em direto: envia sem parar até a app fechar a ligação.
        final res = request.response;
        try {
          for (var i = 0; i < 200; i++) {
            res.add(List.filled(1880, 0x47));
            await res.flush();
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
          await res.close();
        } catch (_) {}
        return;
      }
      if (request.uri.path.contains('falta')) {
        request.response.statusCode = 404;
        await request.response.close();
        return;
      }
      final from = range == null
          ? 0
          : int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)![1]!);
      final res = request.response;
      if (from > 0) {
        res.statusCode = HttpStatus.partialContent;
        res.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $from-${body.length - 1}/${body.length}',
        );
      }
      res.contentLength = body.length - from;
      if (cutFirst && from == 0) {
        // 1.ª ligação cai a meio (como uma rede instável).
        cutFirst = false;
        final socket = await res.detachSocket(writeHeaders: false);
        socket.add(
          'HTTP/1.1 200 OK\r\nContent-Length: ${body.length}\r\n\r\n'.codeUnits,
        );
        socket.add(body.sublist(0, 60000));
        await socket.flush();
        socket.destroy();
        return;
      }
      res.add(body.sublist(from));
      await res.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  PlaylistEntry movie(String id) => PlaylistEntry(
    title: 'Filme: o "regresso"?',
    url: Uri.parse('http://127.0.0.1:${server.port}/movie/ana/segredo/$id.mkv'),
  );

  Future<void> until(DownloadManager m, bool Function() done) async {
    final ready = Completer<void>();
    void check() {
      if (done() && !ready.isCompleted) ready.complete();
    }

    m.addListener(check);
    check();
    await ready.future.timeout(const Duration(seconds: 10));
    m.removeListener(check);
  }

  test('descarrega, retoma depois de a ligação cair e grava', () async {
    final m = DownloadManager(
      directory: () async => dir,
      retryDelay: const Duration(milliseconds: 10),
    );
    final entry = movie('7');
    expect(await m.add([DownloadRequest(entry: entry)]), 1);
    // Repetir não duplica.
    expect(await m.add([DownloadRequest(entry: entry)]), 0);
    await until(m, () => m.itemFor(entry)?.state == DownloadState.done);
    final path = m.localPathFor(entry)!;
    expect(await File(path).readAsBytes(), body);
    expect(requests.length, 2);
    expect(requests.last, startsWith('bytes='));
    // Nome sem caracteres proibidos nem credenciais.
    expect(path, isNot(contains('segredo')));
    expect(path.split(Platform.pathSeparator).last, endsWith('.mkv'));
    expect(path.split(Platform.pathSeparator).last, isNot(contains('"')));

    // Outra sessão lê a lista.
    final again = DownloadManager(directory: () async => dir);
    await again.load();
    expect(again.localPathFor(entry), path);

    await again.remove(again.itemFor(entry)!.key);
    expect(File(path).existsSync(), isFalse);
    expect(again.items, isEmpty);
  });

  test('título que já não existe: falha com mensagem clara', () async {
    final m = DownloadManager(
      directory: () async => dir,
      retryDelay: const Duration(milliseconds: 10),
    );
    final entry = movie('falta');
    await m.add([DownloadRequest(entry: entry)]);
    await until(m, () => m.itemFor(entry)?.state == DownloadState.failed);
    expect(m.itemFor(entry)!.error, contains('já não tem'));
    expect(m.localPathFor(entry), isNull);
  });

  test('em pausa enquanto se vê outra coisa (contas de 1 ligação)', () async {
    final m = DownloadManager(directory: () async => dir);
    m.suspend();
    final entry = movie('9');
    await m.add([DownloadRequest(entry: entry)]);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(m.itemFor(entry)!.state, DownloadState.queued);
    expect(requests, isEmpty);
    m.unsuspend();
    await until(m, () => m.itemFor(entry)?.state == DownloadState.done);
  });

  test('tamanhos legíveis', () {
    expect(formatBytes(350 * 1024 * 1024), '350 MB');
    expect(formatBytes(1288490189), '1,2 GB');
  });

  test('grava um canal agendado e pára à hora marcada', () async {
    final m = DownloadManager(
      directory: () async => dir,
      retryDelay: const Duration(milliseconds: 50),
    );
    final channel = PlaylistEntry(
      title: 'RTC',
      url: Uri.parse('http://127.0.0.1:${server.port}/live/ana/segredo/5.ts'),
    );
    final start = DateTime.now().add(const Duration(milliseconds: 300));
    final error = await m.addRecording(
      channel: channel,
      start: start,
      end: start.add(const Duration(milliseconds: 900)),
      programme: 'Jornal',
    );
    expect(error, isNull);
    final item = m.items.single;
    expect(item.isRecording, isTrue);
    expect(item.state, DownloadState.queued);
    expect(item.key, isNot(contains('segredo')));
    expect(item.title, startsWith('Jornal (RTC '));
    expect(m.isRecordingScheduled(channel, start), isTrue);
    await until(m, () => item.state == DownloadState.done);
    final file = File('${dir.path}${Platform.pathSeparator}${item.file}');
    expect(file.lengthSync(), greaterThan(0));
    expect(item.file, endsWith('.ts'));

    // Programa que já acabou: não agenda.
    expect(
      await m.addRecording(
        channel: channel,
        start: DateTime.now().subtract(const Duration(hours: 2)),
        end: DateTime.now().subtract(const Duration(hours: 1)),
      ),
      contains('já acabou'),
    );
  });

  test('arruma por pastas: Filmes, Séries/série/temporada', () async {
    final m = DownloadManager(
      directory: () async => dir,
      retryDelay: const Duration(milliseconds: 10),
    );
    cutFirst = false;
    final ep = PlaylistEntry(
      title: 'Episódio 1',
      url: Uri.parse('http://127.0.0.1:${server.port}/series/a/b/31.mkv'),
    );
    final film = movie('8');
    await m.add([
      DownloadRequest(
        entry: ep,
        series: 'Casa: de Papel?',
        season: 'Temporada 2',
      ),
      DownloadRequest(entry: film),
    ]);
    await until(m, () => m.items.every((i) => i.state == DownloadState.done));
    final sep = Platform.pathSeparator;
    expect(
      m.localPathFor(ep),
      contains('${sep}Séries${sep}Casa de Papel${sep}Temporada 2$sep'),
    );
    expect(m.localPathFor(film), contains('${sep}Filmes$sep'));
  });

  test('vídeos da pasta antiga passam para "GLOBAL IPTV - Vídeos"', () async {
    final legacy = await Directory.systemTemp.createTemp('gi_old');
    final m = DownloadManager(
      directory: () async => dir,
      retryDelay: const Duration(milliseconds: 10),
    );
    cutFirst = false;
    final film = movie('9');
    await m.add([DownloadRequest(entry: film)]);
    await until(m, () => m.items.every((i) => i.state == DownloadState.done));
    final name = m.items.single.file;
    // Simula a versão antiga: o vídeo estava na pasta antiga, junto de
    // ficheiros que não são da app (ex.: código).
    final sep = Platform.pathSeparator;
    final oldFile = File('${legacy.path}$sep${name.replaceAll('/', sep)}');
    await oldFile.parent.create(recursive: true);
    await File(m.localPathFor(film)!).rename(oldFile.path);
    final code = File('${legacy.path}${sep}pubspec.yaml');
    await code.writeAsString('name: x');

    final again = DownloadManager(
      directory: () async => dir,
      legacyDirectory: () async => legacy,
    );
    await again.load();
    expect(File(again.localPathFor(film)!).existsSync(), isTrue);
    expect(oldFile.existsSync(), isFalse);
    expect(Directory('${legacy.path}${sep}Filmes').existsSync(), isFalse);
    expect(code.existsSync(), isTrue);
    expect(downloadsFolderName, 'GLOBAL IPTV - Vídeos');
  });
}
