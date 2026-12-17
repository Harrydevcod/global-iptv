// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/channel_library.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/live_playback.dart';
import 'package:global_iptv/tv/tv_player_keys.dart';
import 'package:global_iptv/xtream_screen.dart';

PlaylistEntry _xt(String id, {String name = 'Canal', String pass = 'p'}) =>
    PlaylistEntry(
      title: name,
      url: Uri.parse('https://tv.example.invalid:8080/live/u/$pass/$id.ts'),
      epgId: id,
    );

class _Client extends XtreamClient {
  _Client()
    : super(
        server: 'https://tv.example.invalid:8080',
        username: 'u',
        password: 'p',
      );
  @override
  Future<void> authenticate() async {}
  @override
  Future<List<XtreamCategory>> categories(XtreamKind kind) async => [];
  @override
  Future<List<XtreamItem>> load(XtreamKind kind, {String? categoryId}) async =>
      [
        XtreamItem(id: '10', name: 'RTC', kind: kind),
        XtreamItem(id: '11', name: 'TCV', kind: kind),
        XtreamItem(id: '12', name: 'Record', kind: kind),
      ];
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('chave estável: mesmo canal com outro nome ou palavra-passe', () {
    expect(
      channelKey(_xt('7', name: 'RTC')),
      channelKey(_xt('7', name: 'RTC HD')),
    );
    expect(channelKey(_xt('7')), channelKey(_xt('7', pass: 'nova')));
    expect(channelKey(_xt('7')), isNot(channelKey(_xt('8'))));
    expect(
      channelKey(
        PlaylistEntry(title: 'x', url: Uri.parse('https://a.invalid/s.m3u8')),
      ),
      'url|https://a.invalid/s.m3u8',
    );
  });

  test('favoritos e recentes sobrevivem a reinícios', () async {
    final library = ChannelLibrary();
    expect(await library.toggleFavorite(_xt('1')), isTrue);
    await library.toggleFavorite(_xt('2'));
    expect(await library.toggleFavorite(_xt('1')), isFalse);
    await library.toggleFavorite(_xt('1'));
    await library.addRecent(_xt('5', name: 'A'));
    await library.addRecent(_xt('6', name: 'B'));
    await library.addRecent(_xt('5', name: 'A'));

    final reopened = ChannelLibrary();
    await reopened.load();
    expect(reopened.favoriteRank(_xt('2')), 0);
    expect(reopened.favoriteRank(_xt('1')), 1);
    expect(reopened.recents.map((r) => r.title), ['A', 'B']);
    expect(reopened.lastChannel?.epgId, '5');
  });

  test('recentes ficam limitados a 20', () async {
    final library = ChannelLibrary();
    for (var i = 0; i < 25; i++) {
      await library.addRecent(_xt('$i'));
    }
    expect(library.recents, hasLength(ChannelLibrary.maxRecents));
    expect(library.recents.first.epgId, '24');
  });

  test('marcação por números', () {
    expect(channelForNumber('3', 10), 2);
    expect(channelForNumber('11', 10), isNull);
    expect(channelForNumber('0', 10), isNull);
  });

  testWidgets('números, canal anterior e info no comando', (tester) async {
    final digits = <int>[];
    var previous = 0, info = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: TvPlayerKeys(
          onToggle: () {},
          onDigit: digits.add,
          onPreviousChannel: () => previous++,
          onInfo: () => info++,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyEvent(LogicalKeyboardKey.numpad2);
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaLast);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.info);
    expect(digits, [1, 2]);
    expect(previous, 2);
    expect(info, 1);
  });

  testWidgets('estrela adiciona favorito e filtro mostra só favoritos', (
    tester,
  ) async {
    final library = ChannelLibrary();
    await tester.pumpWidget(
      MaterialApp(
        home: XtreamScreen(
          onPlay: (_, _, _) {},
          clientFactory: (_, _, _) => _Client(),
          library: library,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).at(1),
      'https://tv.example.invalid:8080',
    );
    await tester.enterText(find.byType(TextField).at(2), 'u');
    await tester.enterText(find.byType(TextField).at(3), 'p');
    await tester.ensureVisible(find.text('Ligar'));
    await tester.tap(find.text('Ligar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TV em direto'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Adicionar aos favoritos').at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Adicionar aos favoritos').at(0));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remover dos favoritos'), findsNWidgets(2));
    await tester.tap(find.text('★ Favoritos'));
    await tester.pumpAndSettle();
    expect(find.text('TCV'), findsNothing);
    // Ordem do cliente: Record foi marcado primeiro.
    final record = tester.getTopLeft(find.text('Record')).dy;
    final rtc = tester.getTopLeft(find.text('RTC')).dy;
    expect(record < rtc, isTrue);
    await tester.tap(find.text('Recentes'));
    await tester.pumpAndSettle();
    expect(find.text('Ainda não viu nenhum canal.'), findsOneWidget);
  });

  Future<void> openLive(WidgetTester tester, ChannelLibrary library) async {
    await tester.pumpWidget(
      MaterialApp(
        home: XtreamScreen(
          onPlay: (_, _, _) {},
          clientFactory: (_, _, _) => _Client(),
          library: library,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).at(1),
      'https://tv.example.invalid:8080',
    );
    await tester.enterText(find.byType(TextField).at(2), 'u');
    await tester.enterText(find.byType(TextField).at(3), 'p');
    await tester.ensureVisible(find.text('Ligar'));
    await tester.tap(find.text('Ligar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TV em direto'));
    await tester.pumpAndSettle();
  }

  testWidgets('TV em direto abre nos favoritos quando existem', (tester) async {
    final library = ChannelLibrary();
    await library.toggleFavorite(_xt('11', name: 'TCV'));
    await library.addRecent(_xt('12', name: 'Record'));
    await openLive(tester, library);
    expect(find.text('TCV'), findsOneWidget);
    expect(find.text('RTC'), findsNothing);
    expect(find.text('Record'), findsNothing);
  });

  testWidgets('sem favoritos, TV em direto abre nos recentes', (tester) async {
    final library = ChannelLibrary();
    await library.addRecent(_xt('12', name: 'Record'));
    await openLive(tester, library);
    expect(find.text('Record'), findsOneWidget);
    expect(find.text('RTC'), findsNothing);
  });
}
