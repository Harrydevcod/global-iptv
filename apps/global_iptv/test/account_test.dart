// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/account/account_gate.dart';
import 'package:global_iptv/account/app_config.dart';
import 'package:global_iptv/core/source_store.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/main.dart';

final _now = DateTime.utc(2026, 12, 16, 20);

/// Servidor falso: devolve [result] ou lança [error] em `accountInfo`.
class FakeServer {
  XtreamAccount result = const XtreamAccount(
    status: XtreamAccountStatus.active,
  );
  XtreamException? error;
  final logins = <(String, String, String)>[];

  XtreamClient create(String server, String user, String pass) {
    logins.add((server, user, pass));
    return _FakeClient(this, server, user, pass);
  }
}

class _FakeClient extends XtreamClient {
  _FakeClient(this.fake, String server, String user, String pass)
    : super(server: server, username: user, password: pass);
  final FakeServer fake;

  @override
  Future<XtreamAccount> accountInfo({DateTime? now}) async {
    if (fake.error != null) throw fake.error!;
    return fake.result;
  }

  @override
  Future<List<XtreamCategory>> categories(XtreamKind kind) async => [];

  @override
  Future<List<XtreamItem>> load(XtreamKind kind, {String? categoryId}) async =>
      [XtreamItem(id: '1', name: 'Canal de teste', kind: kind)];
}

const _config = AppConfig(
  defaultServer: 'https://tv.example.invalid:8080',
  supportContact: '+238 000 00 00',
);

const _saved = SavedSource(
  name: 'Global IPTV',
  server: 'https://tv.example.invalid:8080',
  username: 'cliente1',
  password: 'segredo',
);

Widget _gate(FakeServer fake, {AppConfig config = _config}) => MaterialApp(
  home: AccountGate(
    config: config,
    clientFactory: fake.create,
    now: () => _now,
    homeBuilder: (_, source, menu) => Scaffold(
      appBar: AppBar(actions: [menu]),
      body: Text('CATALOGO ${source.username}'),
    ),
  ),
);

Future<void> _fillLogin(WidgetTester tester, String user, String pass) async {
  await tester.enterText(find.widgetWithText(TextField, 'Utilizador'), user);
  await tester.enterText(find.widgetWithText(TextField, 'Palavra-passe'), pass);
  await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('estado da conta Xtream', () {
    test('ativa, expirada pela data e suspensa', () {
      final future = (_now.millisecondsSinceEpoch ~/ 1000) + 86400 * 30;
      final past = (_now.millisecondsSinceEpoch ~/ 1000) - 60;
      final active = XtreamAccount.fromUserInfo({
        'status': 'Active',
        'exp_date': '$future',
        'max_connections': '2',
      }, _now);
      expect(active.status, XtreamAccountStatus.active);
      expect(active.maxConnections, 2);
      expect(active.expiresAt!.isAfter(_now), isTrue);
      expect(
        XtreamAccount.fromUserInfo({
          'status': 'Active',
          'exp_date': '$past',
        }, _now).status,
        XtreamAccountStatus.expired,
      );
      expect(
        XtreamAccount.fromUserInfo({'status': 'Banned'}, _now).status,
        XtreamAccountStatus.suspended,
      );
      expect(
        XtreamAccount.fromUserInfo({
          'status': 'Active',
          'exp_date': null,
        }, _now).expiresAt,
        isNull,
      );
    });
  });

  testWidgets('entra com utilizador e palavra-passe no servidor pré-definido', (
    tester,
  ) async {
    final fake = FakeServer();
    await tester.pumpWidget(_gate(fake));
    await tester.pumpAndSettle();
    expect(find.text('Servidor'), findsNothing);
    await _fillLogin(tester, 'cliente1', 'segredo');
    expect(fake.logins.single, (
      'https://tv.example.invalid:8080',
      'cliente1',
      'segredo',
    ));
    expect(find.text('CATALOGO cliente1'), findsOneWidget);
    final stored = await SourceStore.account().read();
    expect(stored.single.username, 'cliente1');
  });

  testWidgets('opções avançadas permitem mudar o servidor', (tester) async {
    final fake = FakeServer();
    await tester.pumpWidget(_gate(fake));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Opções avançadas'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Servidor'),
      'https://outro.example.invalid',
    );
    await _fillLogin(tester, 'u', 'p');
    expect(fake.logins.single.$1, 'https://outro.example.invalid');
    expect(find.text('CATALOGO u'), findsOneWidget);
  });

  testWidgets('sem servidor pré-definido mostra o campo servidor', (
    tester,
  ) async {
    final fake = FakeServer();
    await tester.pumpWidget(_gate(fake, config: const AppConfig()));
    await tester.pumpAndSettle();
    expect(find.text('Servidor'), findsOneWidget);
    expect(find.text('Opções avançadas'), findsNothing);
  });

  testWidgets('credenciais erradas não guardam nada', (tester) async {
    final fake = FakeServer()..error = const XtreamAuthException();
    await tester.pumpWidget(_gate(fake));
    await tester.pumpAndSettle();
    await _fillLogin(tester, 'cliente1', 'errada');
    expect(
      find.text('Utilizador ou palavra-passe incorretos.'),
      findsOneWidget,
    );
    expect(await SourceStore.account().read(), isEmpty);
  });

  testWidgets('conta expirada não entra e explica porquê', (tester) async {
    final fake = FakeServer()
      ..result = XtreamAccount(
        status: XtreamAccountStatus.expired,
        expiresAt: DateTime.utc(2026, 12, 1, 12),
      );
    await tester.pumpWidget(_gate(fake));
    await tester.pumpAndSettle();
    await _fillLogin(tester, 'cliente1', 'segredo');
    expect(
      find.text(
        'A sua subscrição expirou em 01/12/2026. Renove para voltar a ver.',
      ),
      findsOneWidget,
    );
    expect(await SourceStore.account().read(), isEmpty);
  });

  testWidgets('sessão guardada abre o catálogo sem pedir login', (
    tester,
  ) async {
    await SourceStore.account().save([_saved]);
    final fake = FakeServer();
    await tester.pumpWidget(_gate(fake));
    await tester.pumpAndSettle();
    expect(find.text('CATALOGO cliente1'), findsOneWidget);
    expect(fake.logins, hasLength(1));
  });

  testWidgets('conta suspensa depois de entrar bloqueia o catálogo', (
    tester,
  ) async {
    await SourceStore.account().save([_saved]);
    final fake = FakeServer()
      ..result = const XtreamAccount(status: XtreamAccountStatus.suspended);
    await tester.pumpWidget(_gate(fake));
    await tester.pumpAndSettle();
    expect(find.text('Conta suspensa'), findsOneWidget);
    expect(find.text('Apoio ao cliente: +238 000 00 00'), findsOneWidget);
    expect(find.textContaining('CATALOGO'), findsNothing);
    fake.result = const XtreamAccount(status: XtreamAccountStatus.active);
    await tester.tap(find.text('Verificar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('CATALOGO cliente1'), findsOneWidget);
  });

  testWidgets('palavra-passe alterada volta ao login', (tester) async {
    await SourceStore.account().save([_saved]);
    final fake = FakeServer()..error = const XtreamAuthException();
    await tester.pumpWidget(_gate(fake));
    await tester.pumpAndSettle();
    expect(
      find.text('A sua palavra-passe deixou de ser aceite. Entre novamente.'),
      findsOneWidget,
    );
    expect(await SourceStore.account().read(), isEmpty);
  });

  testWidgets('servidor inacessível mostra ecrã sem ligação', (tester) async {
    await SourceStore.account().save([_saved]);
    final fake = FakeServer()
      ..error = const XtreamException('Não foi possível comunicar.');
    await tester.pumpWidget(_gate(fake));
    await tester.pumpAndSettle();
    expect(find.text('Sem ligação ao servidor'), findsOneWidget);
    fake.error = null;
    await tester.tap(find.text('Verificar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('CATALOGO cliente1'), findsOneWidget);
  });

  testWidgets('avisa quando a subscrição está a terminar', (tester) async {
    await SourceStore.account().save([_saved]);
    final fake = FakeServer()
      ..result = XtreamAccount(
        status: XtreamAccountStatus.active,
        expiresAt: _now.add(const Duration(days: 3, hours: 2)),
      );
    await tester.pumpWidget(_gate(fake));
    await tester.pumpAndSettle();
    expect(find.text('A sua subscrição termina em 3 dias.'), findsOneWidget);
  });

  testWidgets('terminar sessão pelo menu da conta', (tester) async {
    await SourceStore.account().save([_saved]);
    final fake = FakeServer();
    await tester.pumpWidget(_gate(fake));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Conta'));
    await tester.pumpAndSettle();
    expect(find.text('Subscrição sem data de fim'), findsOneWidget);
    await tester.tap(find.text('Terminar sessão'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terminar'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Entrar'), findsOneWidget);
    expect(await SourceStore.account().read(), isEmpty);
  });

  testWidgets('app completa abre o catálogo sem escolher fonte', (
    tester,
  ) async {
    await SourceStore.account().save([_saved]);
    final fake = FakeServer();
    await tester.pumpWidget(
      GlobalIptv(config: _config, clientFactory: fake.create),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Escolha o conteúdo que pretende carregar.'),
      findsOneWidget,
    );
    expect(find.text('Mudar de fonte'), findsNothing);
    await tester.tap(find.text('TV em direto'));
    await tester.pumpAndSettle();
    expect(find.text('Canal de teste'), findsOneWidget);
  });
}
