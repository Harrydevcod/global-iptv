import 'package:flutter/gestures.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/my_list.dart';
import 'package:global_iptv/tv/poster_grid.dart';

void main() {
  late List<String> log;

  PosterActions actions({bool inList = false}) => PosterActions(
    onPlay: () => log.add('ver'),
    onDetails: () => log.add('info'),
    onTrailer: () => log.add('trailer'),
    onToggleList: () => log.add('lista'),
    inList: inList,
  );

  Widget card({bool inList = false, bool focus = true}) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 160,
          height: 260,
          child: PosterCard(
            title: 'Maré Alta',
            image: '',
            rating: '7.5',
            onTap: () => log.add('abrir'),
            autofocus: focus,
            actions: actions(inList: inList),
          ),
        ),
      ),
    ),
  );

  setUp(() => log = []);

  testWidgets('rato por cima mostra as ações e cada botão funciona', (
    tester,
  ) async {
    await tester.pumpWidget(card(focus: false));
    expect(find.byKey(const ValueKey('acoes-rapidas')), findsNothing);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(PosterCard)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('acoes-rapidas')), findsOneWidget);
    for (final k in ['rapido-ver', 'rapido-lista', 'rapido-trailer']) {
      await tester.tap(find.byKey(ValueKey(k)));
      await tester.pump();
    }
    await tester.tap(find.byKey(const ValueKey('rapido-info')));
    await tester.pump();
    expect(log, ['ver', 'lista', 'trailer', 'info']);
    await mouse.moveTo(const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('acoes-rapidas')), findsNothing);
  });

  testWidgets('foco do comando mostra as ações; Menu abre a lista', (
    tester,
  ) async {
    await tester.pumpWidget(card(inList: true));
    await tester.pumpAndSettle();
    // PosterCard tem autofocus.
    expect(find.byKey(const ValueKey('acoes-rapidas')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('acao-ver')), findsOneWidget);
    expect(find.text('Tirar da minha lista'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('acao-lista')));
    await tester.pumpAndSettle();
    expect(log, ['lista']);
  });

  testWidgets('OK curto abre; OK seguro abre o menu sem abrir o título', (
    tester,
  ) async {
    await tester.pumpWidget(card());
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(log, ['abrir']);

    log.clear();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(log, isEmpty);
    expect(find.byKey(const ValueKey('acao-info')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('acao-info')));
    await tester.pumpAndSettle();
    expect(log, ['info']);
  });

  testWidgets('Info abre detalhes e Play reproduz', (tester) async {
    await tester.pumpWidget(card());
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.info);
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause);
    await tester.pump();
    expect(log, ['info', 'ver']);
  });

  testWidgets('clique direito abre o menu de ações', (tester) async {
    await tester.pumpWidget(card());
    await tester.pumpAndSettle();
    await tester.tap(
      find.byType(PosterCard),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.text('Pôr na minha lista'), findsOneWidget);
  });

  test('A minha lista guarda por conta e tipo, último primeiro', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final list = MyList();
    await list.load();
    expect(await list.toggle('conta', 'movie', '1'), isTrue);
    expect(await list.toggle('conta', 'series', '1'), isTrue);
    expect(list.contains('conta', 'movie', '1'), isTrue);
    expect(list.contains('outra', 'movie', '1'), isFalse);
    expect(list.order('conta', 'series', '1'), 0);

    final again = MyList();
    await again.load();
    expect(again.contains('conta', 'series', '1'), isTrue);
    expect(await again.toggle('conta', 'movie', '1'), isFalse);
    expect(again.contains('conta', 'movie', '1'), isFalse);
    await again.clear();
    expect(again.contains('conta', 'series', '1'), isFalse);
  });
}
