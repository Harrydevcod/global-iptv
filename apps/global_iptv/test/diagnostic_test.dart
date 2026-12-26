import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/diagnostic.dart';

void main() {
  const log =
      '[2026-12-20T10:00:00.000] vleitor android\nFalhou http://srv.invalid:8080/live/joao/segredo/1.ts\n#0 x\n\n'
      '[2026-12-21T11:30:00.000] android\nOutro erro\n\n';

  test('versão, aparelho e erros recentes primeiro, sem credenciais', () {
    final text = buildDiagnostic(
      version: '0.31.0',
      device: 'android 14',
      language: 'pt',
      log: log,
      now: DateTime(2026, 12, 23, 9, 5),
    );
    expect(text, startsWith('Global IPTV 0.31.0\nAparelho: android 14'));
    expect(text, contains('Hora: 23/12 09:05'));
    expect(text.indexOf('Outro erro'), lessThan(text.indexOf('Falhou')));
    expect(text, isNot(contains('segredo')));
    expect(text, isNot(contains('joao')));
  });

  test('cabe no QR', () {
    final big = List.filled(
      200,
      '[2026-12-20T10:00:00.000] x\n${'e' * 150}\n\n',
    ).join();
    final text = buildDiagnostic(
      version: '1',
      device: 'd',
      language: 'pt',
      log: big,
    );
    expect(text.length, lessThanOrEqualTo(diagnosticMax + 2));
    expect(text, endsWith('…'));
  });
}
