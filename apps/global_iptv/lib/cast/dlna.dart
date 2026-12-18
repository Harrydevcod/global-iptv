import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:xml/xml.dart';

import 'cast_target.dart';
import 'dlna_relay.dart';
import '../l10n/strings.dart';

/// Enviar para a TV por DLNA/UPnP: Samsung, LG, Sony, Philips, Hisense e
/// muitas boxes. A TV recebe o endereço do vídeo e vai buscá-lo sozinha
/// (o PC/telemóvel fica livre). Sem bibliotecas nativas: funciona igual
/// em Windows e Android.
const _ssdpAddress = '239.255.255.250';
const _ssdpPort = 1900;
const _renderer = 'urn:schemas-upnp-org:device:MediaRenderer:1';
const _avTransport = 'urn:schemas-upnp-org:service:AVTransport:1';

/// Pedido SSDP que pergunta "quem reproduz vídeo nesta rede?".
String ssdpSearch({int seconds = 2}) =>
    'M-SEARCH * HTTP/1.1\r\n'
    'HOST: $_ssdpAddress:$_ssdpPort\r\n'
    'MAN: "ssdp:discover"\r\n'
    'MX: $seconds\r\n'
    'ST: $_renderer\r\n'
    '\r\n';

/// Endereço da descrição do aparelho na resposta SSDP (cabeçalho LOCATION).
Uri? ssdpLocation(String response) {
  for (final line in const LineSplitter().convert(response)) {
    final at = line.indexOf(':');
    if (at < 0) continue;
    if (line.substring(0, at).trim().toLowerCase() != 'location') continue;
    final uri = Uri.tryParse(line.substring(at + 1).trim());
    if (uri != null && uri.scheme == 'http' && uri.host.isNotEmpty) return uri;
  }
  return null;
}

/// Lê a descrição XML do aparelho: nome e endereço de controlo AVTransport.
DlnaRenderer? parseRendererDescription(String body, Uri location) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(body);
  } catch (_) {
    return null;
  }
  String? text(XmlElement e, String name) =>
      e.findAllElements(name).firstOrNull?.innerText.trim();
  final base = Uri.tryParse(text(doc.rootElement, 'URLBase') ?? '');
  final root = base != null && base.hasScheme ? base : location;
  for (final device in doc.findAllElements('device')) {
    Uri? control, manager;
    var avType = _avTransport;
    for (final service
        in device
            .findElements('serviceList')
            .expand((l) => l.findElements('service'))) {
      final type = text(service, 'serviceType') ?? '';
      final url = text(service, 'controlURL');
      if (url == null || url.isEmpty) continue;
      if (type.startsWith('urn:schemas-upnp-org:service:AVTransport:')) {
        control = root.resolve(url);
        avType = type;
      } else if (type.startsWith(
        'urn:schemas-upnp-org:service:ConnectionManager:',
      )) {
        manager = root.resolve(url);
      }
    }
    if (control == null) continue;
    final name = text(device, 'friendlyName') ?? location.host;
    return DlnaRenderer(
      name: name.isEmpty ? location.host : name,
      control: control,
      serviceType: avType,
      connectionManager: manager,
    );
  }
  return null;
}

/// Direto Xtream em HLS (`/live/u/p/1.ts` → `/live/u/p/1.m3u8`).
Uri hlsVariant(Uri media) {
  final path = media.path;
  if (!path.toLowerCase().endsWith('.ts')) return media;
  return media.replace(path: '${path.substring(0, path.length - 3)}.m3u8');
}

/// Nomes possíveis do tipo do vídeo, do mais comum para o menos comum.
/// Cada marca usa o seu (a Samsung quer `video/mpeg` para .ts e
/// `video/x-mkv` para .mkv; não conhece `video/mp2t`).
List<String> mimeCandidates(Uri media) {
  final path = media.path.toLowerCase();
  if (path.endsWith('.m3u8')) {
    return ['application/vnd.apple.mpegurl', 'application/x-mpegURL'];
  }
  if (path.endsWith('.ts')) {
    return ['video/mp2t', 'video/mpeg', 'video/vnd.dlna.mpeg-tts'];
  }
  if (path.endsWith('.mp4') || path.endsWith('.m4v')) return ['video/mp4'];
  if (path.endsWith('.mkv')) return ['video/x-matroska', 'video/x-mkv'];
  if (path.endsWith('.avi')) {
    return ['video/x-msvideo', 'video/avi', 'video/x-avi'];
  }
  return ['video/mpeg', 'video/mp4'];
}

/// Tipo do vídeo para a TV: o 1.º da lista que a TV diz aceitar
/// ([accepted], de GetProtocolInfo); sem lista, o mais comum.
String mimeFor(Uri media, {Set<String>? accepted}) {
  final candidates = mimeCandidates(media);
  if (accepted != null && accepted.isNotEmpty) {
    for (final mime in candidates) {
      if (accepted.contains(mime.toLowerCase())) return mime;
    }
  }
  return candidates.first;
}

/// Tipos aceites na resposta GetProtocolInfo (campo Sink).
Set<String> parseSinkMimes(String body) {
  final sink = RegExp(
    r'<Sink>(.*?)</Sink>',
    dotAll: true,
  ).firstMatch(body)?.group(1);
  if (sink == null) return {};
  return {
    for (final entry in sink.split(','))
      if (entry.split(':').length >= 3)
        entry.split(':')[2].trim().toLowerCase(),
  };
}

String _escape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Marcas DLNA que as Samsung/LG exigem para vídeo em fluxo (sem isto
/// recusam o SetAVTransportURI com erro 714/716 ou 500).
const dlnaStreamingFlags =
    'DLNA.ORG_OP=00;DLNA.ORG_CI=0;'
    'DLNA.ORG_FLAGS=01700000000000000000000000000000';

/// Metadados DIDL-Lite (título e tipo) enviados com o endereço.
String didlFor(
  Uri media,
  String title, {
  bool dlnaFlags = true,
  String? mime,
}) =>
    '<DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" '
    'xmlns:dc="http://purl.org/dc/elements/1.1/" '
    'xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">'
    '<item id="0" parentID="-1" restricted="1">'
    '<dc:title>${_escape(title)}</dc:title>'
    '<upnp:class>object.item.videoItem</upnp:class>'
    '<res protocolInfo="http-get:*:${mime ?? mimeFor(media)}:'
    '${dlnaFlags ? dlnaStreamingFlags : '*'}">'
    '${_escape(media.toString())}</res>'
    '</item></DIDL-Lite>';

/// Envelope SOAP de uma ação AVTransport.
String soapEnvelope(
  String serviceType,
  String action,
  Map<String, String> args,
) {
  final body = StringBuffer('<u:$action xmlns:u="$serviceType">');
  args.forEach((k, v) => body.write('<$k>${_escape(v)}</$k>'));
  body.write('</u:$action>');
  return '<?xml version="1.0" encoding="utf-8"?>'
      '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
      's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
      '<s:Body>$body</s:Body></s:Envelope>';
}

class DlnaRenderer extends CastTarget {
  DlnaRenderer({
    required super.name,
    required this.control,
    this.serviceType = _avTransport,
    this.connectionManager,
    this.useRelay = true,
  });

  /// Passar o vídeo pela app (servidor local) antes de dar o URL direto.
  final bool useRelay;

  final Uri control;
  final String serviceType;

  /// ConnectionManager: diz que formatos a TV aceita (GetProtocolInfo).
  final Uri? connectionManager;
  Set<String>? _accepted;

  /// Tipos que a TV aceita (pedido uma vez; vazio se não disser).
  Future<Set<String>> acceptedMimes() async {
    final cached = _accepted;
    if (cached != null) return cached;
    final manager = connectionManager;
    if (manager == null) return _accepted = {};
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      const type = 'urn:schemas-upnp-org:service:ConnectionManager:1';
      final request = await http.postUrl(manager);
      request.headers
        ..set('Content-Type', 'text/xml; charset="utf-8"')
        ..set('SOAPACTION', '"$type#GetProtocolInfo"');
      request.add(utf8.encode(soapEnvelope(type, 'GetProtocolInfo', {})));
      final response = await request.close().timeout(
        const Duration(seconds: 5),
      );
      final body = await response.transform(utf8.decoder).join();
      return _accepted = parseSinkMimes(body);
    } catch (_) {
      return _accepted = {};
    } finally {
      http.close(force: true);
    }
  }

  @override
  String get kind => 'DLNA';

  @override
  String get id => 'dlna|$control';

  Future<void> _call(String action, Map<String, String> args) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final request = await http.postUrl(control);
      request.headers
        ..set('Content-Type', 'text/xml; charset="utf-8"')
        ..set('SOAPACTION', '"$serviceType#$action"');
      request.add(utf8.encode(soapEnvelope(serviceType, action, args)));
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 5), onTimeout: () => '');
      if (response.statusCode >= 300) {
        // Só o código UPnP: o URL do vídeo tem credenciais, nunca o mostrar.
        final code = RegExp(r'<errorCode>(\d+)</errorCode>').firstMatch(body);
        throw CastException(
          tr('A TV recusou o vídeo ({0}, erro {1}).', [
            action,
            code?.group(1) ?? response.statusCode,
          ]),
        );
      }
    } on CastException {
      rethrow;
    } catch (_) {
      throw CastException(
        tr('A TV não respondeu. Está ligada e na mesma rede?'),
      );
    } finally {
      http.close(force: true);
    }
  }

  @override
  Future<void> play(Uri media, {String title = '', bool live = false}) async {
    try {
      await _call('Stop', {'InstanceID': '0'});
    } catch (_) {
      // Algumas TVs dão erro se nada estiver a tocar.
    }
    // Cada marca aceita coisas diferentes: usa o tipo que a TV anuncia,
    // tenta da forma mais completa para a mais simples e, no direto
    // Xtream, também a versão HLS (.m3u8) se a TV a aceitar.
    final accepted = await acceptedMimes();
    final mime = mimeFor(media, accepted: accepted);
    final hls = hlsVariant(media);
    final tryHls =
        live &&
        hls != media &&
        (accepted.isEmpty ||
            mimeCandidates(hls).any((m) => accepted.contains(m.toLowerCase())));
    // 1.º pela própria app (como o Win+K): a TV abre um endereço simples na
    // rede de casa, sem redirecionamentos nem credenciais no URL.
    Uri? relayed;
    if (useRelay) {
      try {
        final local = await localAddressFor(control.host, control.port);
        if (local != null) {
          relayed = (await DlnaRelay.instance()).publish(media, mime, local);
        }
      } catch (_) {
        relayed = null;
      }
    }
    final attempts = <(Uri, String)>[
      if (relayed != null) (relayed, didlFor(relayed, title, mime: mime)),
      if (relayed != null)
        (relayed, didlFor(relayed, title, mime: mime, dlnaFlags: false)),
      (media, didlFor(media, title, mime: mime)),
      (media, didlFor(media, title, mime: mime, dlnaFlags: false)),
      (media, ''),
      if (tryHls) (hls, didlFor(hls, title)),
    ];
    CastException? last;
    for (final (url, meta) in attempts) {
      try {
        await _call('SetAVTransportURI', {
          'InstanceID': '0',
          'CurrentURI': url.toString(),
          'CurrentURIMetaData': meta,
        });
        await _call('Play', {'InstanceID': '0', 'Speed': '1'});
        return;
      } on CastException catch (e) {
        last = e;
        if (e.message.contains('não respondeu')) rethrow;
      }
    }
    throw last ?? CastException(tr('A TV recusou o vídeo.'));
  }

  @override
  Future<void> stop() async {
    try {
      await _call('Stop', {'InstanceID': '0'});
    } finally {
      DlnaRelay.current?.clear();
    }
  }
}

/// Procura TVs/aparelhos DLNA na rede durante [timeout].
Stream<DlnaRenderer> discoverDlna({
  Duration timeout = const Duration(seconds: 4),
}) async* {
  final RawDatagramSocket socket;
  try {
    socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  } catch (_) {
    return;
  }
  final found = StreamController<DlnaRenderer>();
  final seen = <Uri>{};
  final http = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  var pending = 0;
  var closing = false;
  void maybeClose() {
    if (closing && pending == 0 && !found.isClosed) found.close();
  }

  Future<void> describe(Uri location, [InternetAddress? from]) async {
    pending++;
    try {
      final request = await http.getUrl(location).catchError((Object e) {
        // Alguns aparelhos anunciam um IP de outra rede (ex.: 192.168.0.x
        // quando estão em 192.168.2.x): tenta o endereço de onde responderam.
        if (from == null || from.address == location.host) throw e;
        location = location.replace(host: from.address);
        return http.getUrl(location);
      });
      final response = await request.close().timeout(
        const Duration(seconds: 3),
      );
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 3));
      final renderer = parseRendererDescription(body, location);
      if (renderer != null && !found.isClosed) found.add(renderer);
    } catch (_) {
      // Aparelho que não responde: ignora.
    } finally {
      pending--;
      maybeClose();
    }
  }

  socket.listen((event) {
    if (event != RawSocketEvent.read) return;
    final packet = socket.receive();
    if (packet == null) return;
    final location = ssdpLocation(
      utf8.decode(packet.data, allowMalformed: true),
    );
    if (location != null && seen.add(location)) {
      unawaited(describe(location, packet.address));
    }
  });
  final search = utf8.encode(ssdpSearch());
  final target = InternetAddress(_ssdpAddress);
  // Duas vezes: o UDP pode perder-se.
  socket.send(search, target, _ssdpPort);
  Timer(const Duration(milliseconds: 600), () {
    try {
      socket.send(search, target, _ssdpPort);
    } catch (_) {}
  });
  Timer(timeout, () {
    socket.close();
    closing = true;
    maybeClose();
  });
  try {
    yield* found.stream;
  } finally {
    socket.close();
    http.close(force: true);
  }
}
