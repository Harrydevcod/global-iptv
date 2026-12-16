// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/main.dart';
import 'package:global_iptv/operator/activation_api.dart';
import 'package:global_iptv/operator/operator_config.dart';
import 'package:global_iptv/operator/operator_gate.dart';
import 'package:global_iptv/operator/session_store.dart';

const _service = ServiceCredentials(
  server: 'https://tv.example.invalid',
  username: 'cliente1',
  password: 'segredo',
);
final _now = DateTime.utc(2026, 12, 16, 20);

OperatorSession _session({
  AccountStatus status = AccountStatus.active,
  DateTime? checked,
  String message = '',
}) => OperatorSession(
  token: 'tok-1',
  accountName: 'Maria Silva',
  status: status,
  service: _service,
  lastCheckedAt: checked ?? _now,
  message: message,
);

class FakeApi implements ActivationApi {
  FakeApi({this.activateError, this.checkResult, this.checkError});
  ActivationException? activateError;
  AccountCheck? checkResult;
  ActivationException? checkError;
  final codes = <String>[];
  final deviceIds = <String>[];
  int checks = 0, deactivations = 0;

  @override
  Future<OperatorSession> activate({
    required String code,
    required String deviceId,
    required String deviceName,
  }) async {
    codes.add(code);
    deviceIds.add(deviceId);
    if (activateError != null) throw activateError!;
    return _session();
  }

  @override
  Future<AccountCheck> check(String token) async {
    checks++;
    if (checkError != null) throw checkError!;
    return checkResult ?? const AccountCheck(status: AccountStatus.active);
  }

  @override
  Future<void> deactivate(String token) async => deactivations++;
}

const _config = OperatorConfig(
  portalUrl: 'https://portal.example.invalid',
  supportContact: '+238 000 00 00',
);

Widget _gate(FakeApi api, {OperatorConfig config = _config}) => MaterialApp(
  home: OperatorGate(
    config: config,
    api: api,
    store: SessionStore(),
    now: () => _now,
    homeBuilder: (_, session, menu) => Scaffold(
      appBar: AppBar(actions: [menu]),
      body: Text('CATALOGO ${session.service.username}'),
    ),
  ),
);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('normaliza códigos de ativação', () {
    expect(normalizeActivationCode(' abcd-1234 '), 'ABCD1234');
    expect(normalizeActivationCode('ab 12 cd'), 'AB12CD');
    expect(normalizeActivationCode('abc'), isNull);
    expect(normalizeActivationCode('ABCD_1234'), isNull);
  });

  test('o portal exige HTTPS fora do modo de testes', () {
    expect(
      () => HttpActivationApi(portalUrl: 'http://portal.example.invalid'),
      throwsA(isA<ActivationException>()),
    );
    expect(
      HttpActivationApi(
        portalUrl: 'http://192.168.88.10:8080/',
        allowInsecure: true,
      ).base.toString(),
      'http://192.168.88.10:8080',
    );
  });

  test('sessão guardada sobrevive a reinícios', () async {
    final store = SessionStore();
    await store.save(_session(message: 'olá'));
    final read = await store.read();
    expect(read?.token, 'tok-1');
    expect(read?.service.username, 'cliente1');
    expect(read?.message, 'olá');
    final id = await store.deviceId();
    expect(id, hasLength(32));
    expect(await store.deviceId(), id);
  });

  testWidgets('sem portal configurado mostra aviso', (tester) async {
    await tester.pumpWidget(
      _gate(FakeApi(), config: const OperatorConfig(portalUrl: '')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Serviço por configurar'), findsOneWidget);
  });

  testWidgets('ativa com código e abre o catálogo', (tester) async {
    final api = FakeApi();
    await tester.pumpWidget(_gate(api));
    await tester.pumpAndSettle();
    expect(find.text('Ativar este dispositivo'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'abcd-1234');
    await tester.tap(find.text('Ativar'));
    await tester.pumpAndSettle();
    expect(api.codes, ['ABCD1234']);
    expect(api.deviceIds.single, hasLength(32));
    expect(find.text('CATALOGO cliente1'), findsOneWidget);
    expect((await SessionStore().read())?.token, 'tok-1');
  });

  testWidgets('rejeita código mal formatado sem contactar o portal', (
    tester,
  ) async {
    final api = FakeApi();
    await tester.pumpWidget(_gate(api));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '12');
    await tester.tap(find.text('Ativar'));
    await tester.pumpAndSettle();
    expect(api.codes, isEmpty);
    expect(
      find.text('O código tem de ter entre 6 e 12 letras ou números.'),
      findsOneWidget,
    );
  });

  testWidgets('mostra o erro devolvido pelo portal', (tester) async {
    final api = FakeApi(
      activateError: const ActivationException(
        ActivationError.invalidCode,
        'Código de ativação inválido ou expirado.',
      ),
    );
    await tester.pumpWidget(_gate(api));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ZZZZ9999');
    await tester.tap(find.text('Ativar'));
    await tester.pumpAndSettle();
    expect(
      find.text('Código de ativação inválido ou expirado.'),
      findsOneWidget,
    );
    expect(await SessionStore().read(), isNull);
  });

  testWidgets('conta suspensa bloqueia o catálogo', (tester) async {
    await SessionStore().save(_session());
    final api = FakeApi(
      checkResult: const AccountCheck(
        status: AccountStatus.suspended,
        message: 'Fatura de novembro por pagar.',
      ),
    );
    await tester.pumpWidget(_gate(api));
    await tester.pumpAndSettle();
    expect(find.text('Serviço suspenso'), findsOneWidget);
    expect(find.text('Fatura de novembro por pagar.'), findsOneWidget);
    expect(find.textContaining('CATALOGO'), findsNothing);
    api.checkResult = const AccountCheck(status: AccountStatus.active);
    await tester.tap(find.text('Verificar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('CATALOGO cliente1'), findsOneWidget);
  });

  testWidgets('sem rede abre durante o período de tolerância', (tester) async {
    await SessionStore().save(
      _session(checked: _now.subtract(const Duration(hours: 10))),
    );
    final api = FakeApi(
      checkError: const ActivationException(ActivationError.network, 'x'),
    );
    await tester.pumpWidget(_gate(api));
    await tester.pumpAndSettle();
    expect(find.text('CATALOGO cliente1'), findsOneWidget);
  });

  testWidgets('sem rede depois da tolerância pede ligação', (tester) async {
    await SessionStore().save(
      _session(checked: _now.subtract(const Duration(days: 5))),
    );
    final api = FakeApi(
      checkError: const ActivationException(ActivationError.network, 'x'),
    );
    await tester.pumpWidget(_gate(api));
    await tester.pumpAndSettle();
    expect(find.text('Sem ligação ao serviço'), findsOneWidget);
  });

  testWidgets('dispositivo removido no portal volta à ativação', (
    tester,
  ) async {
    await SessionStore().save(_session());
    final api = FakeApi(
      checkError: const ActivationException(ActivationError.unauthorized, 'x'),
    );
    await tester.pumpWidget(_gate(api));
    await tester.pumpAndSettle();
    expect(find.text('Ativar este dispositivo'), findsOneWidget);
    expect(
      find.text('Este dispositivo foi removido da conta. Ative-o novamente.'),
      findsOneWidget,
    );
    expect(await SessionStore().read(), isNull);
  });

  testWidgets('desativa o dispositivo pelo menu da conta', (tester) async {
    await SessionStore().save(_session());
    final api = FakeApi();
    await tester.pumpWidget(_gate(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Conta'));
    await tester.pumpAndSettle();
    expect(find.text('Maria Silva'), findsOneWidget);
    await tester.tap(find.text('Desativar este dispositivo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desativar'));
    await tester.pumpAndSettle();
    expect(api.deactivations, 1);
    expect(find.text('Ativar este dispositivo'), findsOneWidget);
    expect(await SessionStore().read(), isNull);
  });

  testWidgets('app completa abre o catálogo do operador sem login Xtream', (
    tester,
  ) async {
    await SessionStore().save(_session());
    await tester.pumpWidget(GlobalIptv(config: _config, api: FakeApi()));
    await tester.pumpAndSettle();
    expect(
      find.text('Escolha o conteúdo que pretende carregar.'),
      findsOneWidget,
    );
    expect(find.text('Mudar de fonte'), findsNothing);
    expect(find.text('Servidor'), findsNothing);
  });
}
