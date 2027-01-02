import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import 'phone_login.dart';

/// Intermediário do "Entrar com o telemóvel" pela internet (o mesmo serviço
/// da app Samsung, services/login-relay). Funciona com o telemóvel em
/// qualquer rede (dados móveis incluídos). A chave AES-256 é gerada aqui e
/// vai só no #fragmento do QR: o intermediário guarda os dados cifrados e
/// nunca os consegue ler.
const String loginRelay = String.fromEnvironment(
  'GLOBAL_LOGIN_RELAY',
  defaultValue: 'https://iptv.novatech.cv',
);

String b64u(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

Uint8List unb64u(String s) {
  var t = s;
  while (t.length % 4 != 0) {
    t += '=';
  }
  return base64Url.decode(t);
}

/// Decifra o que o telemóvel enviou (AES-GCM, etiqueta de 16 bytes no fim do
/// texto cifrado, como faz o @noble/ciphers). null se a chave não bater ou os
/// dados forem estranhos.
PhoneLoginData? openRelayPayload(Uint8List key, Map<String, dynamic> payload) {
  try {
    final iv = unb64u(payload['iv'] as String);
    final ct = unb64u(payload['ct'] as String);
    final cipher = GCMBlockCipher(AESEngine())
      ..init(false, AEADParameters(KeyParameter(key), 128, iv, Uint8List(0)));
    final plain = cipher.process(ct);
    final d = jsonDecode(utf8.decode(plain));
    if (d is! Map) return null;
    String? str(Object? v, int max) =>
        v is String && v.length <= max ? v : null;
    final server = str(d['server'], 300)?.trim();
    final username = str(d['username'], 200)?.trim();
    final password = str(d['password'], 200);
    final name = str(d['name'] ?? '', 80)?.trim();
    if (server == null ||
        server.isEmpty ||
        username == null ||
        username.isEmpty ||
        password == null ||
        password.isEmpty ||
        name == null) {
      return null;
    }
    return PhoneLoginData(
      server: server,
      username: username,
      password: password,
      name: name,
    );
  } catch (_) {
    return null;
  }
}

/// Resultado da espera: a conta, ou porque terminou sem ela.
enum RelayEnd { expired, bad, stopped }

class PhoneRelaySession {
  PhoneRelaySession._(
    this._client,
    this._base,
    this._id,
    this._token,
    this._key,
    int ttl,
    String server,
    String lang,
  ) : expiresAt = DateTime.now().add(Duration(seconds: ttl)) {
    final parts = ['p=$_id', 'k=${b64u(_key)}'];
    if (server.isNotEmpty) parts.add('s=${Uri.encodeComponent(server)}');
    if (lang.isNotEmpty) parts.add('l=$lang');
    url = '$_base/l#${parts.join('&')}';
  }

  final HttpClient _client;
  final String _base, _id, _token;
  final Uint8List _key;
  final DateTime expiresAt;
  late final String url;
  bool _stopped = false;

  /// Pede um código ao intermediário. Lança erro sem internet.
  static Future<PhoneRelaySession> start({
    String base = loginRelay,
    String server = '',
    String lang = '',
    HttpClient? client,
  }) async {
    final root = base.trim().replaceAll(RegExp(r'/+$'), '');
    if (root.isEmpty) throw StateError('relay');
    final http = client ?? HttpClient();
    http.connectionTimeout = const Duration(seconds: 8);
    final request = await http
        .postUrl(Uri.parse('$root/api/pair'))
        .timeout(const Duration(seconds: 8));
    final response = await request.close().timeout(const Duration(seconds: 8));
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) {
      throw HttpException('relay ${response.statusCode}');
    }
    final d = jsonDecode(body) as Map<String, dynamic>;
    final random = Random.secure();
    final key = Uint8List.fromList(
      List.generate(32, (_) => random.nextInt(256)),
    );
    return PhoneRelaySession._(
      http,
      root,
      d['id'] as String,
      d['token'] as String,
      key,
      (d['ttl'] as num?)?.toInt() ?? 600,
      server,
      lang,
    );
  }

  void stop() => _stopped = true;

  /// Espera pelos dados do telemóvel (pergunta a cada [interval]). Devolve
  /// a conta ou um [RelayEnd].
  Future<Object> wait({Duration interval = const Duration(seconds: 2)}) async {
    while (!_stopped) {
      if (DateTime.now().isAfter(expiresAt)) return RelayEnd.expired;
      try {
        final request = await _client
            .getUrl(Uri.parse('$_base/api/pair/$_id'))
            .timeout(const Duration(seconds: 10));
        request.headers
          ..set('x-token', _token)
          ..set(HttpHeaders.cacheControlHeader, 'no-store');
        final response = await request.close().timeout(
          const Duration(seconds: 10),
        );
        final body = await response.transform(utf8.decoder).join();
        if (_stopped) break;
        if (response.statusCode == 200) {
          final data = openRelayPayload(
            _key,
            jsonDecode(body) as Map<String, dynamic>,
          );
          return data ?? RelayEnd.bad;
        }
        if (response.statusCode == 404) return RelayEnd.expired;
      } catch (_) {
        // Sem rede por um instante: tenta outra vez.
      }
      await Future<void>.delayed(interval);
    }
    return RelayEnd.stopped;
  }
}
