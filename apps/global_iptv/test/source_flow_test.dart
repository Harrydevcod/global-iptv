// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/parental.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/core/source_store.dart';
import 'package:global_iptv/xtream_screen.dart';
import 'dart:async';

class FakeClient extends XtreamClient {
  FakeClient({this.reject = false})
    : super(
        server: 'https://example.invalid',
        username: 'user',
        password: 'pass',
      );
  int authentications = 0;
  final bool reject;
  final calls = <XtreamKind>[];
  @override
  Future<void> authenticate() async {
    authentications++;
    if (reject) throw const XtreamException('Conta inválida');
  }

  @override
  Future<List<XtreamItem>> load(XtreamKind kind, {String? categoryId}) async {
    calls.add(kind);
    return [XtreamItem(id: '1', name: 'Canal de teste', kind: kind)];
  }

  @override
  Future<List<XtreamCategory>> categories(XtreamKind kind) async => [];
}

class SlowCatalogClient extends FakeClient {
  final pending = Completer<List<XtreamItem>>();
  String? requestedCategory;
  @override
  Future<List<XtreamItem>> load(XtreamKind kind, {String? categoryId}) {
    requestedCategory = categoryId;
    return pending.future;
  }

  @override
  Future<List<XtreamCategory>> categories(XtreamKind kind) async => [
    const XtreamCategory('7', '|PT| Filmes'),
  ];
}

void main() {
  testWidgets('mostra categorias enquanto catálogo grande ainda carrega', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final client = SlowCatalogClient();
    await tester.pumpWidget(
      MaterialApp(
        home: XtreamScreen(
          // Fluxo por categoria (o destaque de filmes tem testes próprios).
          movieBrowse: false,
          parental: ParentalControl(),
          onPlay: (_, _, _) {},
          clientFactory: (_, _, _) => client,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).at(1),
      'https://example.invalid',
    );
    await tester.enterText(find.byType(TextField).at(2), 'user');
    await tester.enterText(find.byType(TextField).at(3), 'pass');
    await tester.ensureVisible(find.text('Ligar'));
    await tester.tap(find.text('Ligar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filmes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Categoria'), findsOneWidget);
    // Toca na caixa, não no rótulo (o rótulo não recebe toques).
    await tester.tap(
      find.ancestor(
        of: find.text('Categoria'),
        matching: find.byType(DropdownButtonFormField<String>),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('|PT| Filmes').last);
    await tester.pump();
    expect(client.requestedCategory, '7');
    client.pending.complete([]);
    await tester.pumpAndSettle();
  });
  testWidgets('não guarda fonte quando a autenticação falha', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: XtreamScreen(
          // Fluxo por categoria (o destaque de filmes tem testes próprios).
          movieBrowse: false,
          parental: ParentalControl(),
          onPlay: (_, _, _) {},
          clientFactory: (_, _, _) => FakeClient(reject: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).at(1),
      'https://example.invalid',
    );
    await tester.enterText(find.byType(TextField).at(2), 'user');
    await tester.enterText(find.byType(TextField).at(3), 'wrong');
    await tester.ensureVisible(find.text('Ligar'));
    await tester.tap(find.text('Ligar'));
    await tester.pumpAndSettle();
    expect(find.text('Conta inválida'), findsOneWidget);
    expect(await SourceStore().read(), isEmpty);
  });
  testWidgets(
    'valida e guarda fonte antes de carregar apenas a secção escolhida',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final client = FakeClient();
      Widget screen() => MaterialApp(
        home: XtreamScreen(
          // Fluxo por categoria (o destaque de filmes tem testes próprios).
          movieBrowse: false,
          parental: ParentalControl(),
          onPlay: (_, _, _) {},
          clientFactory: (_, _, _) => client,
        ),
      );
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Sala');
      await tester.enterText(
        find.byType(TextField).at(1),
        'https://example.invalid',
      );
      await tester.enterText(find.byType(TextField).at(2), 'user');
      await tester.enterText(find.byType(TextField).at(3), 'pass');
      await tester.ensureVisible(find.text('Ligar'));
      await tester.tap(find.text('Ligar'));
      await tester.pumpAndSettle();
      expect(client.authentications, 1);
      expect(client.calls, isEmpty);
      expect(
        find.text('Escolha o conteúdo que pretende carregar.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Filmes'));
      await tester.pumpAndSettle();
      expect(client.calls, [XtreamKind.movie]);
      expect(find.text('Canal de teste'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      expect(find.text('As suas fontes'), findsOneWidget);
      expect(find.text('Sala'), findsOneWidget);
    },
  );
}
