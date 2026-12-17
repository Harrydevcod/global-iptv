// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/core/parental.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/search_screen.dart';
import 'package:global_iptv/tv/tv_navigation.dart';
import 'package:global_iptv/xtream_screen.dart';

class _Client extends XtreamClient {
  _Client()
    : super(server: 'https://example.invalid', username: 'u', password: 'p');

  @override
  Future<void> authenticate() async {}

  @override
  Future<List<XtreamCategory>> categories(XtreamKind kind) async => const [
    XtreamCategory('1', 'PT | Generalistas'),
    XtreamCategory('2', 'PT | Desporto'),
  ];

  @override
  Future<List<XtreamItem>> load(XtreamKind kind, {String? categoryId}) async =>
      [
        XtreamItem(id: '10', name: 'RTC', kind: kind, categoryId: '1'),
        XtreamItem(id: '11', name: 'TCV', kind: kind, categoryId: '1'),
        XtreamItem(id: '12', name: 'Record', kind: kind, categoryId: '2'),
      ];
}

/// O elemento com o foco está dentro (é antepassado) de [target]?
bool focusOn(Finder target) {
  final node = FocusManager.instance.primaryFocus;
  // O âmbito da página não conta: é antepassado de tudo.
  if (node == null || node is FocusScopeNode) return false;
  final focused = node.context;
  if (focused == null) return false;
  return find
      .ancestor(
        of: target,
        matching: find.byElementPredicate((e) => identical(e, focused)),
      )
      .evaluate()
      .isNotEmpty;
}

/// Carrega nas [keys] (por ordem, repetidas) até o foco chegar a [target].
Future<bool> moveFocusTo(
  WidgetTester tester,
  Finder target, {
  List<LogicalKeyboardKey> keys = const [LogicalKeyboardKey.arrowDown],
  int max = 40,
}) async {
  for (var i = 0; i < max; i++) {
    if (focusOn(target)) return true;
    trace.add(describeFocus());
    await tester.sendKeyEvent(keys[i % keys.length]);
    await tester.pumpAndSettle();
  }
  return focusOn(target);
}

final trace = <String>[];

String describeFocus() {
  final node = FocusManager.instance.primaryFocus;
  final element = node?.context;
  String? text;
  void visit(Element e) {
    if (text != null) return;
    final w = e.widget;
    if (w is Text) {
      text = w.data;
      return;
    }
    e.visitChildren(visit);
  }

  if (element is Element) visit(element);
  return '${node?.debugLabel ?? ''}[${text ?? element?.widget.runtimeType}]';
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('só com o comando: ligar, TV em direto, categoria, canal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    List<PlaylistEntry>? channels;
    int? start;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => TvNavigation(child: child!),
        home: XtreamScreen(
          onPlay: (_, _, _) {},
          onPlayLive: (_, list, index, _) {
            channels = list;
            start = index;
          },
          parental: ParentalControl(),
          previewVideoBuilder: (_) => const ColoredBox(color: Colors.blue),
          clientFactory: (_, _, _) => _Client(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // O teclado do ecrã escreve nos campos; o resto é só setas e OK.
    await tester.enterText(find.byType(TextField).at(1), 'https://x.invalid');
    await tester.enterText(find.byType(TextField).at(2), 'u');
    await tester.enterText(find.byType(TextField).at(3), 'p');
    expect(
      await moveFocusTo(tester, find.text('Ligar')),
      isTrue,
      reason: 'Ligar: ${trace.take(12).join(' > ')}',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();

    final tv = find.text('TV em direto');
    expect(
      await moveFocusTo(
        tester,
        tv,
        keys: const [
          LogicalKeyboardKey.arrowDown,
          LogicalKeyboardKey.arrowRight,
        ],
      ),
      isTrue,
      reason: 'TV em direto: ${trace.reversed.take(10).join(' > ')}',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();

    // A lista recebe o foco ao abrir; setas para baixo até ao canal.
    final channel = find.descendant(
      of: find.byType(ListTile),
      matching: find.text('TCV'),
    );
    expect(channel, findsWidgets);
    trace.clear();
    trace.add('abriu: ${describeFocus()}');
    expect(
      await moveFocusTo(tester, channel.first),
      isTrue,
      reason: 'canal TCV: ${trace.take(14).join(' > ')}',
    );
    // 1.º OK: pré-visualização (ecrã largo); 2.º OK: ecrã inteiro.
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    if (channels == null) {
      expect(focusOn(channel.first), isTrue, reason: describeFocus());
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
    }
    expect(channels?.map((c) => c.title), contains('TCV'));
    expect(channels![start!].title, 'TCV');
  });

  testWidgets('Ctrl+F e o botão de pesquisa do comando abrem a pesquisa', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => TvNavigation(child: child!),
        home: XtreamScreen(
          onPlay: (_, _, _) {},
          onPlayLive: (_, _, _, _) {},
          parental: ParentalControl(),
          previewVideoBuilder: (_) => const ColoredBox(color: Colors.blue),
          clientFactory: (_, _, _) => _Client(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), 'https://x.invalid');
    await tester.enterText(find.byType(TextField).at(2), 'u');
    await tester.enterText(find.byType(TextField).at(3), 'p');
    await tester.tap(find.text('Ligar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TV em direto'));
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsNothing);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    // Botão de pesquisa do comando Android (KEYCODE_SEARCH).
    await tester.sendKeyEvent(LogicalKeyboardKey.browserSearch);
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsOneWidget);
  });

  test('tema TV: segmentos e etiquetas com contorno branco no foco', () {
    final theme = tvTheme(ThemeData.dark(useMaterial3: true));
    final focused = {WidgetState.focused};
    final side = theme.segmentedButtonTheme.style!.side!.resolve(focused);
    expect(side?.color, tvFocusColor);
    expect(side?.width, 3);
    final chip = theme.chipTheme.side! as WidgetStateBorderSide;
    expect(chip.resolve(focused)?.color, tvFocusColor);
    expect(
      theme.segmentedButtonTheme.style!.overlayColor!.resolve({
        WidgetState.focused,
        WidgetState.selected,
      }),
      isNot(const Color(0x73ff9800)),
    );
  });
}
