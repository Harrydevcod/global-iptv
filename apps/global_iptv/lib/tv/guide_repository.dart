import 'dart:io';
import 'dart:isolate';

import '../core/catalog_cache.dart';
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

  /// Ficheiro de cache por servidor+utilizador: só um resumo, sem o
  /// endereço, o utilizador ou a palavra-passe em claro.
  File cacheFile(XtreamClient client) => _fileFor(_dir, client.accountKey);

  static File _fileFor(Directory dir, String account) => File(
    '${dir.path}${Platform.pathSeparator}'
    'global_iptv_epg_${CatalogDiskCache.hashKey(account)}.xml',
  );

  /// Apaga o guia guardado de uma conta (ao remover a fonte).
  static Future<void> forget(String account, {Directory? dir}) async {
    try {
      final file = _fileFor(dir ?? Directory.systemTemp, account);
      if (await file.exists()) await file.delete();
    } catch (_) {}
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
