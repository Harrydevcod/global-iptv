import 'dart:convert';
import 'dart:io';

import 'channel_library.dart';
import 'm3u.dart';
import 'search.dart';

/// Lista de reserva publicada pelo operador
/// (`--dart-define=GLOBAL_BACKUP_LIST=https://…/reserva.json`).
const backupListUrl = String.fromEnvironment('GLOBAL_BACKUP_LIST');

/// URL alternativo por canal, gerido pelo operador. Formato:
/// `{"channels":[{"stream_id":"123","url":"https://…"},
///               {"name":"RTC","url":"https://…"}]}`.
/// Por `stream_id` (Xtream) ou pelo nome (sem acentos nem maiúsculas).
class BackupSources {
  BackupSources({Map<String, Uri>? byId, Map<String, Uri>? byName})
    : _byId = byId ?? {},
      _byName = byName ?? {};

  final Map<String, Uri> _byId, _byName;
  bool get isEmpty => _byId.isEmpty && _byName.isEmpty;

  static BackupSources parse(Object? data) {
    final byId = <String, Uri>{}, byName = <String, Uri>{};
    final rows = data is Map ? data['channels'] : null;
    if (rows is List) {
      for (final row in rows.whereType<Map>()) {
        final url = Uri.tryParse('${row['url'] ?? ''}');
        if (url == null || !['http', 'https'].contains(url.scheme)) continue;
        final id = row['stream_id']?.toString().trim() ?? '';
        final name = normalizeForSearch(row['name']?.toString() ?? '');
        if (id.isNotEmpty) byId[id] = url;
        if (name.isNotEmpty) byName[name] = url;
      }
    }
    return BackupSources(byId: byId, byName: byName);
  }

  /// URL de reserva do canal, ou null. Nunca devolve o próprio URL.
  Uri? backupFor(PlaylistEntry channel) {
    final key = channelKey(channel);
    final id = key.startsWith('xt|') ? key.split('|').last : channel.epgId;
    final hit =
        (id == null ? null : _byId[id]) ??
        _byName[normalizeForSearch(channel.title)];
    return hit == channel.url ? null : hit;
  }
}

/// Lista partilhada; carregada uma vez por sessão, em segundo plano.
BackupSources backupSources = BackupSources();
Future<void>? _loading;

Future<void> loadBackupSources({String url = backupListUrl}) {
  if (url.isEmpty) return Future.value();
  return _loading ??= () async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await http.getUrl(Uri.parse(url));
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      if (response.statusCode == 200) {
        final text = await response
            .transform(utf8.decoder)
            .join()
            .timeout(const Duration(seconds: 8));
        backupSources = BackupSources.parse(jsonDecode(text));
      }
    } catch (_) {
      _loading = null; // Tenta outra vez na próxima falha.
    } finally {
      http.close(force: true);
    }
  }();
}
