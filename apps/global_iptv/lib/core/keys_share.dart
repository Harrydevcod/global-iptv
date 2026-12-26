import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'api_keys.dart';
import 'phone_login.dart';

/// "Enviar chaves para a TV": o PC abre por 5 minutos um pequeno servidor
/// na rede local e mostra endereço e código. A app da TV pede
/// `GET http://IP:9124/global-iptv/chaves?pin=CÓDIGO` e recebe as chaves
/// uma única vez. Código errado 5 vezes fecha. Nada passa pela internet.
class KeyShareServer {
  KeyShareServer._(this._server, this.ip, this.pin, this._keys, this._extra);

  static const port = 9124;
  static const ttl = Duration(minutes: 5);
  static const path = '/global-iptv/chaves';

  final HttpServer _server;
  final String ip, pin;
  final Map<String, String> _keys;
  final Map<String, String> _extra;
  final _sent = Completer<bool>();
  Timer? _expire;
  int _wrong = 0;

  /// true quando a TV levou as chaves; false se expirou ou foi fechado.
  Future<bool> get sent => _sent.future;

  /// Nomes usados na resposta (iguais aos da app da TV).
  static const names = <ApiService, String>{
    ApiService.gemini: 'gemini',
    ApiService.groq: 'groq',
    ApiService.deepl: 'deepl',
    ApiService.tmdb: 'tmdb',
    ApiService.youtube: 'youtube',
    ApiService.openSubtitles: 'opensubtitles',
    ApiService.subdl: 'subdl',
  };

  static String randomPin([Random? random]) {
    final r = random ?? Random.secure();
    return List.generate(6, (_) => r.nextInt(10)).join();
  }

  /// Abre o servidor. Lança [SocketException] se não houver rede local ou
  /// a porta estiver ocupada.
  static Future<KeyShareServer> start(
    Map<ApiService, String> keys, {
    Map<String, String> extra = const {},
    String? address,
    int listenPort = port,
  }) async {
    final ip = address ?? await PhoneLoginServer.localAddress();
    if (ip == null) {
      throw const SocketException('sem rede local');
    }
    final server = await HttpServer.bind(InternetAddress.anyIPv4, listenPort);
    final share = KeyShareServer._(server, ip, randomPin(), {
      for (final e in keys.entries)
        if (names[e.key] != null) names[e.key]!: e.value,
    }, extra);
    share._expire = Timer(ttl, () => unawaited(share.close()));
    server.listen(share._handle, onError: (_) {});
    return share;
  }

  int get listenPort => _server.port;

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    res.headers
      ..set('Access-Control-Allow-Origin', '*')
      ..set('Access-Control-Allow-Methods', 'GET, OPTIONS')
      ..set('Cache-Control', 'no-store');
    try {
      if (req.method == 'OPTIONS') {
        res.statusCode = HttpStatus.noContent;
      } else if (req.method != 'GET' || req.uri.path != path) {
        res.statusCode = HttpStatus.notFound;
      } else if (req.uri.queryParameters['pin'] != pin) {
        _wrong++;
        res.statusCode = HttpStatus.forbidden;
        if (_wrong >= 5) unawaited(Future(close));
      } else {
        res.headers.contentType = ContentType.json;
        res.write(
          jsonEncode({
            'kind': 'keys',
            'version': 1,
            'keys': {
              for (final e in _keys.entries)
                if (e.value.trim().isNotEmpty) e.key: e.value.trim(),
            },
            ..._extra,
          }),
        );
        if (!_sent.isCompleted) _sent.complete(true);
        unawaited(Future(close));
      }
    } finally {
      await res.close();
    }
  }

  Future<void> close() async {
    _expire?.cancel();
    if (!_sent.isCompleted) _sent.complete(false);
    await _server.close(force: true);
  }
}
