import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/catalog_cache.dart';
import 'package:global_iptv/core/parental.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/subtitles/subtitle_providers.dart';
import 'package:global_iptv/tv/guide_repository.dart';
import 'package:global_iptv/xtream_screen.dart';

class _Client extends XtreamClient {
  _Client(String server, String user)
    : super(server: server, username: user, password: 'segredo');

  @override
  Future<void> authenticate() async {
    account = AccountStatus.fromJson({
      'exp_date': '${DateTime(2030, 3, 12).millisecondsSinceEpoch ~/ 1000}',
      'max_connections': '2',
      'active_cons': '1',
    });
  }

  @override
  Future<List<XtreamCategory>> categories(XtreamKind kind) async => const [];
}

const _key = 'global_iptv_xtream_sources_v1';

String _sources() => jsonEncode([
  {
    'name': 'Sala',
    'server': 'https://a.example',
    'username': 'ana',
    'password': 'segredo',
  },
  {
    'name': 'Quarto',
    'server': 'https://b.example',
    'username': 'rui',
    'password': 'segredo',
  },
]);

void main() {
  test('estado da conta: data de fim, ligações e aviso de 7 dias', () {
    final now = DateTime(2026, 12, 17);
    final soon = AccountStatus.fromJson({
      'exp_date': '${DateTime(2026, 12, 20).millisecondsSinceEpoch ~/ 1000}',
      'max_connections': '1',
      'active_cons': '0',
      'is_trial': '1',
    });
    expect(soon.describe(now), [
      'conta ativa até 20/12/2026',
      '0 de 1 ligação em uso',
      'conta de teste',
    ]);
    expect(soon.expiresSoon(now), isTrue);
    final open = AccountStatus.fromJson({'exp_date': null});
    expect(open.describe(now), ['conta sem data de fim']);
    expect(open.expiresSoon(now), isFalse);
    final ended = AccountStatus.fromJson({
      'exp_date': '${DateTime(2026, 1, 2).millisecondsSinceEpoch ~/ 1000}',
    });
    expect(ended.describe(now).first, 'conta terminou a 02/01/2026');
  });

  test('cópias locais: apagar uma conta deixa as outras', () async {
    final dir = await Directory.systemTemp.createTemp('gi_cache_');
    addTearDown(() => dir.delete(recursive: true));
    final cache = CatalogDiskCache(dir: dir);
    final a = CatalogDiskCache.keyFor('a.example:443|ana', 'get_series', {});
    final b = CatalogDiskCache.keyFor('b.example:443|rui', 'get_series', {});
    await cache.write(a, Uint8List.fromList([1]));
    await cache.write(b, Uint8List.fromList([2]));
    await cache.clearAccount('a.example:443|ana');
    expect(await cache.read(a), isNull);
    expect(await cache.read(b), isNotNull);
    // Nenhum nome de ficheiro tem o servidor ou o utilizador.
    final names = dir.listSync().map((e) => e.path).join(' ');
    expect(names, isNot(contains('example')));
    expect(names, isNot(contains('rui')));
  });

  test('guia: ficheiro sem dados da conta e apagado ao remover', () async {
    final dir = await Directory.systemTemp.createTemp('gi_epg_');
    addTearDown(() => dir.delete(recursive: true));
    final client = _Client('https://a.example', 'ana');
    addTearDown(client.close);
    final file = GuideRepository(cacheDir: dir).cacheFile(client);
    expect(file.path, isNot(contains('ana')));
    expect(file.path, isNot(contains(base64Url.encode(utf8.encode('a.')))));
    await file.writeAsString('<tv/>');
    await GuideRepository.forget(client.accountKey, dir: dir);
    expect(file.existsSync(), isFalse);
  });

  test('legendas: erros técnicos nunca aparecem no ecrã', () {
    const own = SubtitleProviderException('SubDL respondeu 403.');
    expect(SubtitleProviderException.describe(own), 'SubDL respondeu 403.');
    final leaky = HttpException(
      'falhou',
      uri: Uri.parse('https://api.example/x?api_key=CHAVE'),
    );
    final text = SubtitleProviderException.describe(leaky);
    expect(text, isNot(contains('CHAVE')));
    expect(text, isNot(contains('api.example')));
  });

  testWidgets('fonte ativa mostra ligação e estado da conta', (tester) async {
    FlutterSecureStorage.setMockInitialValues({_key: _sources()});
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: XtreamScreen(
          onPlay: (_, _, _) {},
          parental: ParentalControl(),
          clientFactory: (server, user, _) => _Client(server, user),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sala'));
    await tester.pumpAndSettle();
    expect(find.text('Fonte ativa: Sala · a.example'), findsOneWidget);
    expect(find.textContaining('Ligada · resposta em'), findsOneWidget);
    expect(find.textContaining('conta ativa até 12/03/2030'), findsOneWidget);
    expect(find.textContaining('1 de 2 ligações em uso'), findsOneWidget);
    // Nunca a palavra-passe.
    expect(find.textContaining('segredo'), findsNothing);
  });

  testWidgets('remover uma fonte apaga-a e às suas cópias locais', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({_key: _sources()});
    late Directory dir;
    late CatalogDiskCache cache;
    late String keep, gone;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('gi_rm_');
      cache = CatalogDiskCache(dir: dir);
      gone = CatalogDiskCache.keyFor('a.example:443|ana', 'get_series', {});
      keep = CatalogDiskCache.keyFor('b.example:443|rui', 'get_series', {});
      await cache.write(gone, Uint8List.fromList([1]));
      await cache.write(keep, Uint8List.fromList([2]));
    });
    addTearDown(() => dir.deleteSync(recursive: true));
    await tester.pumpWidget(
      MaterialApp(
        home: XtreamScreen(
          onPlay: (_, _, _) {},
          parental: ParentalControl(),
          catalogCache: cache,
          guideDir: dir,
          clientFactory: (server, user, _) => _Client(server, user),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('remover-fonte-0')));
    await tester.pumpAndSettle();
    expect(find.text('Remover "Sala"?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirmar-remover')));
    // Apagar ficheiros é E/S real: deixa-a correr entre fotogramas.
    for (var i = 0; i < 40 && find.text('Sala').evaluate().isNotEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Sala'), findsNothing);
    expect(find.text('Quarto'), findsOneWidget);
    final saved = await const FlutterSecureStorage().read(key: _key);
    expect(saved, isNot(contains('ana')));
    await tester.runAsync(() async {
      expect(await cache.read(gone), isNull);
      expect(await cache.read(keep), isNotNull);
    });
  });

  testWidgets('editar uma fonte não mostra a palavra-passe e substitui-a', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({_key: _sources()});
    await tester.pumpWidget(
      MaterialApp(
        home: XtreamScreen(
          onPlay: (_, _, _) {},
          parental: ParentalControl(),
          clientFactory: (server, user, _) => _Client(server, user),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('editar-fonte-0')));
    await tester.pumpAndSettle();
    final fields = tester.widgetList<TextField>(find.byType(TextField));
    expect(fields.map((f) => f.controller?.text), isNot(contains('segredo')));
    await tester.enterText(find.byType(TextField).at(1), 'https://c.example');
    await tester.enterText(find.byType(TextField).at(3), 'nova');
    await tester.tap(find.text('Ligar'));
    await tester.pumpAndSettle();
    final saved = await const FlutterSecureStorage().read(key: _key);
    expect(saved, contains('c.example'));
    expect(saved, isNot(contains('a.example')));
    expect(saved, contains('b.example'));
  });
}
