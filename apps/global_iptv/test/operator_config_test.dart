// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/operator_config.dart';
import 'package:global_iptv/tv/operator_messages.dart';

const sample = '''
{
  "minVersion": "0.40.0",
  "support": "WhatsApp do suporte",
  "messages": [
    {"id": "manut", "title": "Manutenção", "body": "Sábado das 2h às 4h.",
     "level": "warning", "from": "2026-12-01T00:00:00Z",
     "until": "2027-01-01T00:00:00Z"},
    {"id": "tv", "title": "Só TV", "body": "x", "platforms": ["android"]},
    {"id": "", "title": "sem id", "body": "x"},
    {"id": "velha", "title": "Antiga", "body": "x",
     "until": "2020-01-01T00:00:00Z"}
  ]
}''';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  final now = DateTime.utc(2026, 12, 23);

  test('lê mensagens válidas, datas, plataformas e versão mínima', () {
    final c = OperatorConfig.parse(sample);
    expect(c.messages.map((m) => m.id), ['manut', 'tv', 'velha']);
    expect(c.messages.first.warning, isTrue);
    expect(c.active(now, 'windows').map((m) => m.id), ['manut']);
    expect(c.active(now, 'android').map((m) => m.id), ['manut', 'tv']);
    expect(c.outdated('0.34.0'), isTrue);
    expect(c.outdated('0.40.0'), isFalse);
    expect(c.support, 'WhatsApp do suporte');
  });

  test('ficheiro estranho não rebenta e textos longos são cortados', () {
    expect(OperatorConfig.parse('[]').messages, isEmpty);
    final c = OperatorConfig.parse(
      '{"minVersion":"latest","messages":[{"id":"a","title":"t","body":"${'x' * 900}"}]}',
    );
    expect(c.minVersion, isNull);
    expect(c.messages.single.body.length, lessThanOrEqualTo(601));
  });

  testWidgets('ao abrir: pede atualização e mostra cada mensagem uma vez', (
    tester,
  ) async {
    final store = OperatorConfigStore(url: '');
    await store.load();
    store.config = OperatorConfig.parse(sample);
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final done = showPendingOperatorNotices(
      ctx,
      store,
      version: '0.34.0',
      now: now,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('versao-antiga')), findsOneWidget);
    await tester.tap(find.text('Entendi'));
    await tester.pumpAndSettle();
    expect(find.text('Manutenção'), findsOneWidget);
    await tester.tap(find.text('Entendi'));
    await tester.pumpAndSettle();
    await done;
    expect(store.unseen(now, currentPlatformName), isEmpty);
  });
}
