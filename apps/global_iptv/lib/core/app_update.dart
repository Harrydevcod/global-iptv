import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

/// Onde a app vê a última versão publicada (GitHub Releases do projeto).
/// Um operador pode apontar para o seu servidor com --dart-define.
const updateFeedUrl = String.fromEnvironment(
  'GLOBAL_UPDATE_URL',
  defaultValue:
      'https://api.github.com/repos/Harrydevcod/global-iptv/releases/latest',
);

/// Canal de atualizações, como na app Samsung: "beta" recebe cada versão
/// publicada; "estável" só as aprovadas (release com "(estável)" no nome).
/// Enquanto nenhuma versão estiver aprovada, o estável recebe a última.
enum UpdateChannel { stable, beta }

const defaultUpdateChannel = String.fromEnvironment(
  'GLOBAL_UPDATE_CHANNEL',
  defaultValue: 'stable',
);

/// Marca de aprovação no nome da release.
const stableMark = '(estável)';

/// Releases lidas de uma vez (máximo do GitHub).
const releasePage = 100;

/// Escolhe a release do canal numa lista de /releases (mais nova primeiro).
/// Se a lista vier cheia e sem nenhuma aprovada, a aprovada é mais antiga
/// do que a página: o estável não atualiza (antes recebia a última, que
/// não estava aprovada).
Object? pickChannelRelease(List<Object?> releases, UpdateChannel channel) {
  final published = [
    for (final r in releases)
      if (r is Map && r['draft'] != true) r,
  ];
  if (channel == UpdateChannel.beta) {
    return published.isEmpty ? null : published.first;
  }
  for (final r in published) {
    if ('${r['name'] ?? ''}'.contains(stableMark)) return r;
  }
  if (releases.length >= releasePage) return null;
  for (final r in published) {
    if (r['prerelease'] != true) return r;
  }
  return null;
}

/// Ficheiro de uma versão (APK ou instalador).
class UpdateAsset {
  const UpdateAsset(this.name, this.url, this.size);

  final String name, url;
  final int size;
}

/// Versão publicada.
class AppRelease {
  const AppRelease({
    required this.version,
    required this.notes,
    required this.page,
    required this.assets,
  });

  final String version, notes, page;
  final List<UpdateAsset> assets;

  /// Lê a resposta de /releases/latest do GitHub.
  static AppRelease? fromGitHub(Object? json) {
    if (json is! Map) return null;
    final tag = '${json['tag_name'] ?? ''}'.trim();
    final version = tag.startsWith('v') ? tag.substring(1) : tag;
    if (parseVersion(version) == null) return null;
    final assets = <UpdateAsset>[
      for (final a in (json['assets'] as List? ?? const []))
        if (a is Map && a['browser_download_url'] is String)
          UpdateAsset(
            '${a['name']}',
            a['browser_download_url'] as String,
            (a['size'] as num?)?.toInt() ?? 0,
          ),
    ];
    return AppRelease(
      version: version,
      notes: '${json['body'] ?? ''}'.trim(),
      page: '${json['html_url'] ?? ''}',
      assets: assets,
    );
  }
}

/// "0.15.0" → [0, 15, 0]; null se não for uma versão.
List<int>? parseVersion(String value) {
  final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)').firstMatch(value.trim());
  if (m == null) return null;
  return [for (var i = 1; i <= 3; i++) int.parse(m[i]!)];
}

/// true se [candidate] for mais recente do que [current].
bool isNewerVersion(String candidate, String current) {
  final a = parseVersion(candidate), b = parseVersion(current);
  if (a == null || b == null) return false;
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

/// Plataforma para escolher o ficheiro certo da versão.
enum UpdateTarget { windows, android64, android32, androidX64, none }

UpdateTarget currentUpdateTarget() {
  if (Platform.isWindows) return UpdateTarget.windows;
  if (Platform.isAndroid) {
    return switch (Abi.current()) {
      Abi.androidArm64 => UpdateTarget.android64,
      Abi.androidArm => UpdateTarget.android32,
      Abi.androidX64 => UpdateTarget.androidX64,
      _ => UpdateTarget.none,
    };
  }
  return UpdateTarget.none;
}

/// Ficheiro da versão para este aparelho (nomes dados pelo CI).
UpdateAsset? pickAsset(List<UpdateAsset> assets, UpdateTarget target) {
  bool Function(String) match = switch (target) {
    UpdateTarget.windows => (n) => n.toLowerCase().endsWith('.exe'),
    UpdateTarget.android64 => (n) => n.endsWith('-64bits.apk'),
    UpdateTarget.android32 => (n) => n.endsWith('-32bits.apk'),
    UpdateTarget.androidX64 => (n) => n.endsWith('-emulador-PC.apk'),
    UpdateTarget.none => (_) => false,
  };
  for (final asset in assets) {
    if (match(asset.name)) return asset;
  }
  return null;
}

/// Resultado de abrir o instalador.
enum InstallResult {
  /// O instalador abriu (no Windows a app fecha a seguir).
  started,

  /// Android: falta autorizar a app a instalar; abriram-se as definições.
  needsPermission,
  failed,
}

/// Procura, descarrega e instala versões novas.
class AppUpdater {
  AppUpdater({
    HttpClient Function()? client,
    FlutterSecureStorage? storage,
    this.feedUrl = updateFeedUrl,
    this.target,
  }) : _client = client ?? HttpClient.new,
       _storage = storage ?? const FlutterSecureStorage();

  final HttpClient Function() _client;
  final FlutterSecureStorage _storage;
  final String feedUrl;
  final UpdateTarget? target;

  static const _lastCheckKey = 'global_iptv_update_check_v1';
  static const _channelKey = 'global_iptv_update_channel_v1';

  UpdateChannel channel = defaultUpdateChannel == 'beta'
      ? UpdateChannel.beta
      : UpdateChannel.stable;

  Future<void> loadChannel() async {
    try {
      final raw = await _storage.read(key: _channelKey);
      if (raw != null) {
        channel = raw == 'beta' ? UpdateChannel.beta : UpdateChannel.stable;
      }
    } catch (_) {}
  }

  Future<void> setChannel(UpdateChannel value) async {
    channel = value;
    try {
      await _storage.write(key: _channelKey, value: value.name);
    } catch (_) {}
  }

  /// Feed do GitHub: a lista de releases (para escolher pelo canal).
  bool get _isGitHubLatest => feedUrl.endsWith('/releases/latest');
  static const _channel = MethodChannel('global_iptv/update');

  UpdateTarget get _target => target ?? currentUpdateTarget();

  /// true se este aparelho pode atualizar-se sozinho.
  bool get supported => _target != UpdateTarget.none;

  /// Última versão publicada se for mais nova do que [current] e tiver
  /// ficheiro para este aparelho; null caso contrário (ou sem internet).
  Future<AppRelease?> check(String current) async {
    final client = _client()..connectionTimeout = const Duration(seconds: 10);
    try {
      await loadChannel();
      final url = _isGitHubLatest
          ? feedUrl.replaceFirst(RegExp(r'/latest$'), '?per_page=$releasePage')
          : feedUrl;
      final request = await client.getUrl(Uri.parse(url));
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.userAgentHeader, 'GlobalIPTV-app');
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      if (response.statusCode != 200) {
        await response.drain<void>();
        return null;
      }
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15));
      final json = jsonDecode(body);
      final release = AppRelease.fromGitHub(
        json is List ? pickChannelRelease(json, channel) : json,
      );
      if (release == null || !isNewerVersion(release.version, current)) {
        return null;
      }
      if (pickAsset(release.assets, _target) == null) return null;
      return release;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Procura sozinha no máximo uma vez por dia.
  Future<AppRelease?> checkDaily(String current, {DateTime? now}) async {
    final time = now ?? DateTime.now();
    try {
      final raw = await _storage.read(key: _lastCheckKey);
      final last = raw == null ? null : DateTime.tryParse(raw);
      if (last != null && time.difference(last) < const Duration(hours: 20)) {
        return null;
      }
      await _storage.write(key: _lastCheckKey, value: time.toIso8601String());
    } catch (_) {}
    return check(current);
  }

  /// Descarrega o ficheiro desta versão para a pasta temporária.
  Future<File> download(
    AppRelease release, {
    void Function(int received, int total)? onProgress,
  }) async {
    final asset = pickAsset(release.assets, _target);
    if (asset == null) throw const FileSystemException('sem ficheiro');
    final base = await getTemporaryDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}updates');
    await dir.create(recursive: true);
    // Só a versão que vai ser instalada fica na pasta.
    await for (final old in dir.list()) {
      try {
        await old.delete(recursive: true);
      } catch (_) {}
    }
    final file = File('${dir.path}${Platform.pathSeparator}${asset.name}');
    final client = _client()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(Uri.parse(asset.url));
      request.headers.set(HttpHeaders.userAgentHeader, 'GlobalIPTV-app');
      final response = await request.close();
      if (response.statusCode != 200) {
        await response.drain<void>();
        throw HttpException('HTTP ${response.statusCode}');
      }
      final total = response.contentLength > 0
          ? response.contentLength
          : asset.size;
      final sink = file.openWrite();
      var received = 0;
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
      } finally {
        await sink.close();
      }
      if (total > 0 && received < total) {
        throw const HttpException('transferência incompleta');
      }
      return file;
    } finally {
      client.close(force: true);
    }
  }

  /// Abre o instalador. No Windows corre o instalador em modo silencioso
  /// (na língua da app) e fecha a app; ele volta a abri-la no fim.
  Future<InstallResult> install(File file, {String language = 'pt'}) async {
    try {
      if (Platform.isWindows) {
        await Process.start(file.path, [
          '/SILENT',
          '/SP-',
          '/NOCANCEL',
          '/CLOSEAPPLICATIONS',
          '/LANG=$language',
        ], mode: ProcessStartMode.detached);
        // Dá tempo ao instalador para arrancar antes de a app fechar.
        await Future<void>.delayed(const Duration(milliseconds: 600));
        exit(0);
      }
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod<String>('install', {
          'path': file.path,
        });
        return switch (result) {
          'started' => InstallResult.started,
          'permission' => InstallResult.needsPermission,
          _ => InstallResult.failed,
        };
      }
    } catch (_) {}
    return InstallResult.failed;
  }
}

/// Global da app. Fica desligado nos testes; main() liga-o.
final appUpdater = AppUpdater();
bool autoUpdateChecks = false;
