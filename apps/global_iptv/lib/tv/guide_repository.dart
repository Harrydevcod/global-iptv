import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import '../core/xmltv.dart';
import '../core/xtream.dart';

/// Guia completo (xmltv.php) com cache em disco de 12 h. A leitura do XML
/// corre noutro isolate para a interface nunca congelar.
class GuideRepository {
  GuideRepository({
    Directory? cacheDir,
    this.maxAge = const Duration(hours: 12),
    DateTime Function()? clock,
    this.parse = _parseInIsolate,
  }) : _dir = cacheDir ?? Directory.systemTemp,
       _clock = clock ?? DateTime.now;

  final Directory _dir;
  final Duration maxAge;
  final DateTime Function() _clock;
  final Future<XmltvGuide> Function(
    String xml,
    Set<String> channels,
    DateTime from,
    DateTime until,
  )
  parse;

  static Future<XmltvGuide> _parseInIsolate(
    String xml,
    Set<String> channels,
    DateTime from,
    DateTime until,
  ) => Isolate.run(
    () => parseXmltv(xml, channels: channels, from: from, until: until),
  );

  /// Ficheiro de cache por servidor+utilizador (sem a palavra-passe).
  File cacheFile(XtreamClient client) {
    final id = base64Url
        .encode(utf8.encode(client.accountKey))
        .replaceAll('=', '');
    return File('${_dir.path}${Platform.pathSeparator}global_iptv_epg_$id.xml');
  }

  /// Guia dos [channels] (ids XMLTV) de 2 h atrás até 24 h à frente.
  Future<XmltvGuide> load(
    XtreamClient client,
    Set<String> channels, {
    bool refresh = false,
  }) async {
    final file = cacheFile(client);
    final now = _clock();
    String? xml;
    if (!refresh && await file.exists()) {
      final age = now.difference(await file.lastModified());
      if (age < maxAge) xml = await file.readAsString();
    }
    if (xml == null) {
      xml = await client.xmltv();
      try {
        await file.writeAsString(xml, flush: true);
      } catch (_) {
        // Sem espaço ou sem permissão: o guia funciona na mesma, sem cache.
      }
    }
    final utc = now.toUtc();
    return parse(
      xml,
      channels,
      utc.subtract(const Duration(hours: 2)),
      utc.add(const Duration(hours: 24)),
    );
  }
}
