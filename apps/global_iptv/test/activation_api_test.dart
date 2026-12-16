import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/operator/activation_api.dart';

/// Portal falso em localhost para validar o contrato HTTP.
Future<(HttpServer, HttpActivationApi, List<HttpRequest>)> _portal(
  Future<void> Function(HttpRequest request, Object? body) handler,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final seen = <HttpRequest>[];
  server.listen((request) async {
    seen.add(request);
    final text = await utf8.decodeStream(request);
    await handler(request, text.isEmpty ? null : jsonDecode(text));
    await request.response.close();
  });
  final api = HttpActivationApi(
    portalUrl: 'http://127.0.0.1:${server.port}/',
    allowInsecure: true,
  );
  return (server, api, seen);
}

void _json(HttpRequest request, int status, Object body) {
  request.response.statusCode = status;
  request.response.headers.contentType = ContentType.json;
  request.response.write(jsonEncode(body));
}

void main() {
  test('ativa e lê a resposta do portal', () async {
    Object? received;
    final (server, api, seen) = await _portal((request, body) async {
      received = body;
      _json(request, 200, {
        'token': 'tok',
        'account': {'name': 'Maria', 'status': 'active'},
        'service': {
          'server': 'https://tv.example.invalid',
          'username': 'u1',
          'password': 'p1',
        },
        'support_contact': '+238 1',
      });
    });
    addTearDown(() => server.close(force: true));
    final session = await api.activate(
      code: 'ABCD1234',
      deviceId: 'dev',
      deviceName: 'Sala',
    );
    expect(seen.single.method, 'POST');
    expect(seen.single.uri.path, '/api/iptv/v1/activate');
    final body = received as Map;
    expect(body['code'], 'ABCD1234');
    expect(body['device_id'], 'dev');
    expect(session.token, 'tok');
    expect(session.status, AccountStatus.active);
    expect(session.service.username, 'u1');
    expect(session.supportContact, '+238 1');
  });

  test('traduz erros do portal', () async {
    final (server, api, _) = await _portal((request, body) async {
      _json(request, 409, {
        'error': 'device_limit',
        'message': 'Já tem 3 dispositivos ativos.',
      });
    });
    addTearDown(() => server.close(force: true));
    await expectLater(
      api.activate(code: 'ABCD1234', deviceId: 'd', deviceName: 'x'),
      throwsA(
        isA<ActivationException>()
            .having((e) => e.kind, 'kind', ActivationError.deviceLimit)
            .having(
              (e) => e.message,
              'message',
              'Já tem 3 dispositivos ativos.',
            ),
      ),
    );
  });

  test('verifica a conta com o token e deteta revogação', () async {
    var revoked = false;
    final (server, api, seen) = await _portal((request, body) async {
      if (revoked) {
        _json(request, 401, {'error': 'revoked'});
        return;
      }
      _json(request, 200, {
        'account': {
          'name': 'Maria',
          'status': 'suspended',
          'message': 'Pagamento em atraso.',
        },
      });
    });
    addTearDown(() => server.close(force: true));
    final check = await api.check('tok');
    expect(seen.single.headers.value('authorization'), 'Bearer tok');
    expect(seen.single.uri.path, '/api/iptv/v1/session');
    expect(check.status, AccountStatus.suspended);
    expect(check.message, 'Pagamento em atraso.');
    expect(check.service, isNull);
    revoked = true;
    await expectLater(
      api.check('tok'),
      throwsA(
        isA<ActivationException>().having(
          (e) => e.kind,
          'kind',
          ActivationError.unauthorized,
        ),
      ),
    );
  });

  test('portal inacessível dá erro de rede', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = server.port;
    await server.close(force: true);
    final api = HttpActivationApi(
      portalUrl: 'http://127.0.0.1:$port',
      allowInsecure: true,
    );
    await expectLater(
      api.check('tok'),
      throwsA(
        isA<ActivationException>().having(
          (e) => e.kind,
          'kind',
          ActivationError.network,
        ),
      ),
    );
  });
}
