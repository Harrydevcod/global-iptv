import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:multicast_dns/multicast_dns.dart';

import 'cast_target.dart';
import '../l10n/strings.dart';

/// Enviar para Chromecast e TVs Android/Google TV (Chromecast integrado).
/// Fala o protocolo Cast v2 diretamente (TLS na porta 8009) com a app
/// "Default Media Receiver" da Google, que toca HLS e MP4.
const defaultMediaReceiver = 'CC1AD845';
const _nsConnection = 'urn:x-cast:com.google.cast.tp.connection';
const _nsHeartbeat = 'urn:x-cast:com.google.cast.tp.heartbeat';
const _nsReceiver = 'urn:x-cast:com.google.cast.receiver';
const _nsMedia = 'urn:x-cast:com.google.cast.media';

// --- CastMessage (protobuf) codificado à mão: só 6 campos simples. ---

void _varint(BytesBuilder out, int value) {
  var v = value;
  while (v >= 0x80) {
    out.addByte((v & 0x7f) | 0x80);
    v >>= 7;
  }
  out.addByte(v);
}

void _string(BytesBuilder out, int field, String value) {
  final bytes = utf8.encode(value);
  _varint(out, (field << 3) | 2);
  _varint(out, bytes.length);
  out.add(bytes);
}

/// Mensagem Cast com o prefixo de 4 bytes (tamanho, big-endian).
Uint8List encodeCastMessage({
  required String source,
  required String destination,
  required String namespace,
  required String payload,
}) {
  final body = BytesBuilder();
  _varint(body, (1 << 3) | 0); // protocol_version
  _varint(body, 0); // CASTV2_1_0
  _string(body, 2, source);
  _string(body, 3, destination);
  _string(body, 4, namespace);
  _varint(body, (5 << 3) | 0); // payload_type
  _varint(body, 0); // STRING
  _string(body, 6, payload);
  final bytes = body.toBytes();
  final out = BytesBuilder()
    ..add((ByteData(4)..setUint32(0, bytes.length)).buffer.asUint8List())
    ..add(bytes);
  return out.toBytes();
}

/// Lê uma CastMessage (sem o prefixo): devolve namespace e payload.
({String namespace, String payload})? decodeCastMessage(Uint8List data) {
  var i = 0;
  int readVarint() {
    var result = 0, shift = 0;
    while (i < data.length) {
      final b = data[i++];
      result |= (b & 0x7f) << shift;
      if (b < 0x80) return result;
      shift += 7;
    }
    throw const FormatException('varint');
  }

  String? namespace, payload;
  try {
    while (i < data.length) {
      final key = readVarint();
      final field = key >> 3, wire = key & 7;
      if (wire == 0) {
        readVarint();
      } else if (wire == 2) {
        final len = readVarint();
        final value = data.sublist(i, i + len);
        i += len;
        if (field == 4) namespace = utf8.decode(value);
        if (field == 6) payload = utf8.decode(value, allowMalformed: true);
      } else {
        return null;
      }
    }
  } catch (_) {
    return null;
  }
  if (namespace == null || payload == null) return null;
  return (namespace: namespace, payload: payload);
}

/// Endereço que o Chromecast consegue tocar: o direto Xtream em `.ts` passa
/// a `.m3u8` (o recetor da Google não toca MPEG-TS solto).
Uri castableUrl(Uri media) {
  final segments = media.pathSegments;
  final live = segments.indexOf('live');
  if (live >= 0 && media.path.toLowerCase().endsWith('.ts')) {
    final path = media.path.substring(0, media.path.length - 3);
    return media.replace(path: '$path.m3u8');
  }
  return media;
}

String castContentType(Uri media) {
  final path = media.path.toLowerCase();
  if (path.endsWith('.m3u8')) return 'application/x-mpegURL';
  if (path.endsWith('.mp4') || path.endsWith('.m4v')) return 'video/mp4';
  if (path.endsWith('.mkv')) return 'video/x-matroska';
  if (path.endsWith('.webm')) return 'video/webm';
  return 'video/mp4';
}

class ChromecastDevice extends CastTarget {
  ChromecastDevice({required super.name, required this.host, this.port = 8009});

  final String host;
  final int port;

  @override
  String get kind => 'Chromecast';

  @override
  String get id => 'cast|$host:$port';

  SecureSocket? _socket;
  Timer? _heartbeat;
  String? _transport, _session;
  final _incoming = StreamController<Map<String, Object?>>.broadcast();
  var _requestId = 1;
  final _buffer = BytesBuilder();

  void _send(
    String namespace,
    Map<String, Object?> payload, {
    String to = 'receiver-0',
  }) {
    _socket?.add(
      encodeCastMessage(
        source: 'sender-0',
        destination: to,
        namespace: namespace,
        payload: jsonEncode(payload),
      ),
    );
  }

  void _onData(Uint8List chunk) {
    _buffer.add(chunk);
    var data = _buffer.toBytes();
    while (data.length >= 4) {
      final len = ByteData.sublistView(data, 0, 4).getUint32(0);
      if (data.length < 4 + len) break;
      final message = decodeCastMessage(data.sublist(4, 4 + len));
      data = data.sublist(4 + len);
      if (message == null) continue;
      try {
        final json = jsonDecode(message.payload);
        if (json is! Map<String, Object?>) continue;
        if (message.namespace == _nsHeartbeat && json['type'] == 'PING') {
          _send(_nsHeartbeat, {'type': 'PONG'});
          continue;
        }
        _incoming.add(json);
      } catch (_) {}
    }
    _buffer
      ..clear()
      ..add(data);
  }

  Future<void> _connect() async {
    if (_socket != null) return;
    try {
      _socket = await SecureSocket.connect(
        host,
        port,
        // O Chromecast usa um certificado próprio, não de uma autoridade.
        onBadCertificate: (_) => true,
        timeout: const Duration(seconds: 5),
      );
    } catch (_) {
      throw CastException(
        tr('O Chromecast não respondeu. Está ligado e na mesma rede?'),
      );
    }
    _socket!.listen(
      _onData,
      onError: (_) => _drop(),
      onDone: _drop,
      cancelOnError: true,
    );
    _send(_nsConnection, {'type': 'CONNECT'});
    _heartbeat = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _send(_nsHeartbeat, {'type': 'PING'}),
    );
  }

  void _drop() {
    _heartbeat?.cancel();
    _heartbeat = null;
    _socket?.destroy();
    _socket = null;
    _transport = null;
    _session = null;
  }

  Future<Map<String, Object?>> _waitFor(
    bool Function(Map<String, Object?>) test,
  ) => _incoming.stream
      .firstWhere(test)
      .timeout(
        const Duration(seconds: 12),
        onTimeout: () =>
            throw CastException(tr('O Chromecast não abriu o vídeo.')),
      );

  Future<void> _launch() async {
    if (_transport != null) return;
    final id = _requestId++;
    final reply = _waitFor((m) {
      if (m['type'] != 'RECEIVER_STATUS') return false;
      final apps = (m['status'] as Map?)?['applications'];
      return apps is List &&
          apps.any((a) => a is Map && a['appId'] == defaultMediaReceiver);
    });
    _send(_nsReceiver, {
      'type': 'LAUNCH',
      'appId': defaultMediaReceiver,
      'requestId': id,
    });
    final status = await reply;
    final app = ((status['status'] as Map)['applications'] as List)
        .whereType<Map>()
        .firstWhere((a) => a['appId'] == defaultMediaReceiver);
    _transport = '${app['transportId']}';
    _session = '${app['sessionId']}';
    _send(_nsConnection, {'type': 'CONNECT'}, to: _transport!);
  }

  @override
  Future<void> play(Uri media, {String title = '', bool live = false}) async {
    await _connect();
    await _launch();
    final url = castableUrl(media);
    final id = _requestId++;
    final reply = _waitFor(
      (m) =>
          (m['type'] == 'MEDIA_STATUS' && m['requestId'] == id) ||
          (m['type'] == 'LOAD_FAILED' || m['type'] == 'LOAD_CANCELLED'),
    );
    _send(_nsMedia, {
      'type': 'LOAD',
      'requestId': id,
      'autoplay': true,
      'media': {
        'contentId': url.toString(),
        'streamType': live || url.path.endsWith('.m3u8') ? 'LIVE' : 'BUFFERED',
        'contentType': castContentType(url),
        'metadata': {'metadataType': 0, 'title': title},
      },
    }, to: _transport!);
    final result = await reply;
    if (result['type'] != 'MEDIA_STATUS') {
      throw CastException(
        tr(
          'O Chromecast não consegue tocar este vídeo (formato não suportado).',
        ),
      );
    }
  }

  @override
  Future<void> stop() async {
    final session = _session;
    if (_socket != null && session != null) {
      _send(_nsReceiver, {
        'type': 'STOP',
        'sessionId': session,
        'requestId': _requestId++,
      });
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
    _drop();
  }
}

/// Procura Chromecasts e TVs com Chromecast integrado durante [timeout].
Stream<ChromecastDevice> discoverChromecasts({
  Duration timeout = const Duration(seconds: 4),
}) async* {
  final client = MDnsClient();
  try {
    await client.start();
  } catch (_) {
    return;
  }
  const service = '_googlecast._tcp.local';
  final seen = <String>{};
  try {
    final ptrs = client.lookup<PtrResourceRecord>(
      ResourceRecordQuery.serverPointer(service),
      timeout: timeout,
    );
    await for (final ptr in ptrs) {
      String? name;
      await for (final txt in client.lookup<TxtResourceRecord>(
        ResourceRecordQuery.text(ptr.domainName),
        timeout: const Duration(seconds: 2),
      )) {
        for (final line in txt.text.split('\n')) {
          if (line.startsWith('fn=')) name = line.substring(3);
        }
      }
      await for (final srv in client.lookup<SrvResourceRecord>(
        ResourceRecordQuery.service(ptr.domainName),
        timeout: const Duration(seconds: 2),
      )) {
        await for (final ip in client.lookup<IPAddressResourceRecord>(
          ResourceRecordQuery.addressIPv4(srv.target),
          timeout: const Duration(seconds: 2),
        )) {
          final host = ip.address.address;
          if (!seen.add('$host:${srv.port}')) continue;
          yield ChromecastDevice(
            name: name ?? ptr.domainName.split('.').first,
            host: host,
            port: srv.port,
          );
          break;
        }
      }
    }
  } catch (_) {
    // Rede sem multicast: não encontra nada.
  } finally {
    client.stop();
  }
}
