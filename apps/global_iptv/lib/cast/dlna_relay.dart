import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'dlna.dart' show dlnaStreamingFlags;

/// Servidor pequeno na própria app que passa o vídeo à TV, como faz o
/// "Transmitir" do Windows (Win+K).
///
/// Porquê: muitas TV (Samsung, erro 716) não conseguem abrir o URL do
/// fornecedor (redirecionamentos, cabeçalhos, porta), mas abrem um endereço
/// simples na rede de casa. A TV também deixa de ver o URL com credenciais:
/// só recebe `http://<ip do PC>:<porta>/m/<código>.ts`.
class DlnaRelay {
  DlnaRelay._(this._server) {
    _server.listen(
      (request) => unawaited(_handle(request)),
      onError: (Object _) {},
    );
  }

  static DlnaRelay? _instance;
  static Future<DlnaRelay>? _starting;

  /// O servidor, se já arrancou.
  static DlnaRelay? get current => _instance;

  /// Arranca uma vez (porta livre qualquer) e fica a servir.
  static Future<DlnaRelay> instance() {
    final ready = _instance;
    if (ready != null) return Future.value(ready);
    return _starting ??= HttpServer.bind(InternetAddress.anyIPv4, 0)
        .then((server) => _instance = DlnaRelay._(server))
        .whenComplete(() => _starting = null);
  }

  final HttpServer _server;
  final _routes = <String, _Route>{};
  final _random = Random.secure();

  /// Ligação atual ao fornecedor: contas com 1 ligação só aguentam uma,
  /// por isso um pedido novo da TV fecha a anterior.
  HttpClient? _upstream;

  int get port => _server.port;

  /// Endereço que a TV vai pedir, servido a partir de [local] (o IP deste
  /// aparelho na rede da TV).
  Uri publish(Uri source, String mime, InternetAddress local) {
    _routes.clear();
    final token = List.generate(
      16,
      (_) => _random.nextInt(36).toRadixString(36),
    ).join();
    final path = source.path.toLowerCase();
    final dot = path.lastIndexOf('.');
    final ext = dot >= 0 && path.length - dot <= 5 ? path.substring(dot) : '';
    _routes[token] = _Route(source, mime);
    return Uri(
      scheme: 'http',
      host: local.address,
      port: port,
      path: '/m/$token$ext',
    );
  }

  /// Deixa de servir e larga a ligação ao fornecedor.
  void clear() {
    _routes.clear();
    _upstream?.close(force: true);
    _upstream = null;
  }

  static String? tokenOf(String path) {
    final match = RegExp(r'^/m/([a-z0-9]+)').firstMatch(path);
    return match?.group(1);
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    final route = _routes[tokenOf(request.uri.path) ?? ''];
    if (route == null) {
      response.statusCode = HttpStatus.notFound;
      await response.close().catchError((Object _) {});
      return;
    }
    final headers = response.headers;
    headers
      ..set(HttpHeaders.contentTypeHeader, route.mime)
      ..set('transferMode.dlna.org', 'Streaming')
      ..set('contentFeatures.dlna.org', dlnaStreamingFlags)
      ..persistentConnection = false;
    // A Samsung pergunta primeiro com HEAD: responde já, sem abrir uma
    // ligação ao fornecedor (num direto ela nunca acabaria).
    if (request.method == 'HEAD') {
      headers.chunkedTransferEncoding = false;
      await response.close().catchError((Object _) {});
      return;
    }
    // Só uma ligação ao fornecedor de cada vez.
    _upstream?.close(force: true);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..autoUncompress = false;
    _upstream = client;
    try {
      final upstream = await client.getUrl(route.source);
      upstream.followRedirects = true;
      upstream.maxRedirects = 8;
      final range = request.headers.value(HttpHeaders.rangeHeader);
      if (range != null) upstream.headers.set(HttpHeaders.rangeHeader, range);
      final reply = await upstream.close();
      response.statusCode = reply.statusCode == HttpStatus.partialContent
          ? HttpStatus.partialContent
          : reply.statusCode < 300
          ? HttpStatus.ok
          : HttpStatus.badGateway;
      final contentRange = reply.headers.value(HttpHeaders.contentRangeHeader);
      if (contentRange != null) {
        headers.set(HttpHeaders.contentRangeHeader, contentRange);
      }
      if (reply.headers.value(HttpHeaders.acceptRangesHeader) != null) {
        headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      }
      // Direto: sem tamanho e sem "chunked" (algumas TV não o aceitam);
      // a ligação fecha no fim.
      headers.chunkedTransferEncoding = false;
      headers.contentLength = reply.contentLength;
      if (response.statusCode >= 300) {
        client.close(force: true);
        await response.close();
        return;
      }
      await response.addStream(reply);
      await response.close();
    } catch (_) {
      try {
        response.statusCode = HttpStatus.badGateway;
      } catch (_) {
        // Cabeçalhos já enviados: a TV fechou ou o fornecedor caiu.
      }
      await response.close().catchError((Object _) {});
    } finally {
      if (identical(_upstream, client)) _upstream = null;
      client.close(force: true);
    }
  }
}

class _Route {
  const _Route(this.source, this.mime);
  final Uri source;
  final String mime;
}

/// IP deste aparelho na rede onde está [host] (o da TV): o endereço com
/// mais dígitos iniciais em comum (evita VPN como Tailscale/Radmin).
/// Nota: `Socket.address` dá o IP da TV, não o nosso.
Future<InternetAddress?> localAddressFor(String host, [int port = 0]) async {
  try {
    final target = InternetAddress.tryParse(host);
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    final addresses = [
      for (final i in interfaces)
        for (final a in i.addresses)
          if ((target?.isLoopback ?? false) || !a.isLoopback)
            if (!a.isLinkLocal) a,
    ];
    return pickLocalAddress(addresses, target);
  } catch (_) {
    return null;
  }
}

/// Escolhe, entre [mine], o da mesma rede que [target].
InternetAddress? pickLocalAddress(
  List<InternetAddress> mine,
  InternetAddress? target,
) {
  if (mine.isEmpty) return null;
  if (target == null) return mine.first;
  final t = target.rawAddress;
  int common(InternetAddress a) {
    final r = a.rawAddress;
    var bits = 0;
    for (var i = 0; i < r.length && i < t.length; i++) {
      final x = r[i] ^ t[i];
      if (x == 0) {
        bits += 8;
        continue;
      }
      var mask = 0x80;
      while (mask > 0 && x & mask == 0) {
        bits++;
        mask >>= 1;
      }
      break;
    }
    return bits;
  }

  final sorted = [...mine]..sort((a, b) => common(b).compareTo(common(a)));
  return sorted.first;
}
