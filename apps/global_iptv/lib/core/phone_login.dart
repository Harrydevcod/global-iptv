import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Dados da conta escritos no telemóvel.
class PhoneLoginData {
  const PhoneLoginData({
    required this.server,
    required this.username,
    required this.password,
    this.name = '',
  });

  final String server, username, password, name;
}

/// Textos da página do telemóvel (na língua da app).
class PhoneLoginTexts {
  const PhoneLoginTexts({
    this.title = 'Entrar na GLOBAL IPTV',
    this.intro =
        'Escreva os dados da conta. Vão diretamente para a TV, pela sua rede Wi-Fi.',
    this.name = 'Nome da fonte (opcional)',
    this.server = 'Servidor',
    this.username = 'Utilizador',
    this.password = 'Palavra-passe',
    this.send = 'Enviar para a TV',
    this.done = 'Pronto! Veja a TV: a conta está a ser ligada.',
    this.missing = 'Preencha o servidor, o utilizador e a palavra-passe.',
  });

  final String title, intro, name, server, username, password, send, done;
  final String missing;
}

/// Servidor local de uso único: a TV mostra um QR com o endereço, o
/// telemóvel (na mesma rede) abre a página e envia a conta. Fecha sozinho
/// depois de receber os dados ou passados [lifetime].
class PhoneLoginServer {
  PhoneLoginServer({
    this.texts = const PhoneLoginTexts(),
    this.defaultServer = '',
    this.lifetime = const Duration(minutes: 10),
  });

  final PhoneLoginTexts texts;
  final String defaultServer;
  final Duration lifetime;

  HttpServer? _server;
  Timer? _expiry;
  final _done = Completer<PhoneLoginData?>();
  late final String token = _randomToken();

  /// Endereço a pôr no QR (null se não houver rede local).
  Uri? address;

  /// Dados recebidos (null se fechar sem dados).
  Future<PhoneLoginData?> get result => _done.future;

  static String _randomToken() {
    const chars = 'abcdefghijkmnpqrstuvwxyz23456789';
    final random = Random.secure();
    return List.generate(12, (_) => chars[random.nextInt(chars.length)]).join();
  }

  /// IPv4 privado deste aparelho (Wi-Fi/cabo), ou null.
  static Future<String?> localAddress() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      String? fallback;
      for (final interface in interfaces) {
        for (final address in interface.addresses) {
          final ip = address.address;
          if (!isPrivateIPv4(ip)) continue;
          final name = interface.name.toLowerCase();
          // VPNs (Tailscale, Radmin…) não servem para o telemóvel.
          if (name.contains('tailscale') ||
              name.contains('radmin') ||
              name.contains('vpn') ||
              name.startsWith('tun')) {
            continue;
          }
          if (ip.startsWith('192.168.')) return ip;
          fallback ??= ip;
        }
      }
      return fallback;
    } catch (_) {
      return null;
    }
  }

  static bool isPrivateIPv4(String ip) {
    final parts = ip.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((p) => p == null)) return false;
    final a = parts[0]!, b = parts[1]!;
    return a == 10 ||
        (a == 192 && b == 168) ||
        (a == 172 && b >= 16 && b <= 31);
  }

  /// Liga o servidor; devolve o endereço (null sem rede local).
  Future<Uri?> start({String? host}) async {
    final ip = host ?? await localAddress();
    if (ip == null) return null;
    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    _server = server;
    address = Uri(scheme: 'http', host: ip, port: server.port, path: '/$token');
    _expiry = Timer(lifetime, () => unawaited(close()));
    server.listen(_handle, onError: (_) {});
    return address;
  }

  Future<void> close() async {
    _expiry?.cancel();
    final server = _server;
    _server = null;
    if (!_done.isCompleted) _done.complete(null);
    await server?.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    response.headers
      ..set(HttpHeaders.cacheControlHeader, 'no-store')
      ..contentType = ContentType.html;
    try {
      if (request.uri.path != '/$token') {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }
      if (request.method == 'POST') {
        if ((request.contentLength) > 8192) {
          response.statusCode = HttpStatus.requestEntityTooLarge;
          await response.close();
          return;
        }
        final body = await utf8.decoder
            .bind(request)
            .join()
            .timeout(const Duration(seconds: 10));
        if (body.length > 8192) throw const FormatException();
        final form = Uri.splitQueryString(body);
        final data = PhoneLoginData(
          server: (form['server'] ?? '').trim(),
          username: (form['username'] ?? '').trim(),
          password: form['password'] ?? '',
          name: (form['name'] ?? '').trim(),
        );
        if (data.server.isEmpty ||
            data.username.isEmpty ||
            data.password.isEmpty) {
          response.write(_page(error: texts.missing, data: data));
          await response.close();
          return;
        }
        response.write(_page(done: true));
        await response.close();
        if (!_done.isCompleted) _done.complete(data);
        unawaited(close());
        return;
      }
      response.write(_page());
      await response.close();
    } catch (_) {
      try {
        response.statusCode = HttpStatus.badRequest;
        await response.close();
      } catch (_) {}
    }
  }

  static String _escape(String value) =>
      const HtmlEscape(HtmlEscapeMode.attribute).convert(value);

  String _page({bool done = false, String? error, PhoneLoginData? data}) {
    final t = texts;
    final e = _escape;
    final body = done
        ? '<p class="ok">${e(t.done)}</p>'
        : '''
<p>${e(t.intro)}</p>
${error == null ? '' : '<p class="err">${e(error)}</p>'}
<form method="post" autocomplete="off">
<label>${e(t.name)}<input name="name" maxlength="80" value="${e(data?.name ?? '')}"></label>
<label>${e(t.server)}<input name="server" type="url" inputmode="url" required value="${e(data?.server ?? defaultServer)}" placeholder="https://servidor:porta"></label>
<label>${e(t.username)}<input name="username" required autocapitalize="off" value="${e(data?.username ?? '')}"></label>
<label>${e(t.password)}<input name="password" type="password" required></label>
<button type="submit">${e(t.send)}</button>
</form>''';
    return '''<!DOCTYPE html>
<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>${e(t.title)}</title>
<style>
body{margin:0;font-family:system-ui,sans-serif;background:#090e1c;color:#e8ecf5;padding:24px}
h1{font-size:22px;margin:0 0 12px}h1 b{color:#a77cff}
label{display:block;margin:14px 0 4px;font-size:14px;color:#b6bfd3}
input{display:block;width:100%;box-sizing:border-box;margin-top:6px;padding:12px;font-size:16px;border-radius:10px;border:1px solid #3b2f63;background:#151b2d;color:#fff}
button{margin-top:22px;width:100%;padding:14px;font-size:17px;font-weight:700;border:0;border-radius:12px;background:#ff9800;color:#111}
.ok{font-size:18px;color:#8be28b}.err{color:#ff7b7b}
</style></head><body>
<h1>GLOBAL <b>IPTV</b></h1>
$body
</body></html>''';
  }
}
