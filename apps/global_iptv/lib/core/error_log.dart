import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Tira credenciais de um texto (URLs Xtream, parâmetros, user:pass@).
String scrubSecrets(String text) => text
    .replaceAllMapped(
      RegExp(
        r'(username|password|api_key|apikey|token)=([^&\s"]+)',
        caseSensitive: false,
      ),
      (m) => '${m[1]}=***',
    )
    .replaceAllMapped(
      RegExp(r'/(live|movie|series|timeshift)/[^/\s]+/[^/\s]+/'),
      (m) => '/${m[1]}/***/***/',
    )
    // Forma curta das listas M3U: http://servidor/utilizador/senha/123.ts
    .replaceAllMapped(
      RegExp(
        r'(https?://[^/\s]+)/(?!live/|movie/|series/|timeshift/)[^/\s?]+/[^/\s?]+/(\d+(?:\.\w+)?)(?=[\s"?]|$)',
      ),
      (m) => '${m[1]}/***/***/${m[2]}',
    )
    .replaceAllMapped(
      RegExp(r'(https?://)[^/\s:@]+:[^/\s@]+@'),
      (m) => '${m[1]}***@',
    )
    .replaceAllMapped(RegExp(r'Bearer\s+[A-Za-z0-9._\-]+'), (_) => 'Bearer ***')
    // Chaves de API soltas (Google, Groq, tokens JWT do TMDB).
    .replaceAll(RegExp(r'AIza[0-9A-Za-z_\-]{30,}'), 'AIza***')
    .replaceAll(RegExp(r'gsk_[0-9A-Za-z]{20,}'), 'gsk_***')
    .replaceAll(
      RegExp(r'eyJ[0-9A-Za-z_\-]{10,}\.[0-9A-Za-z_\-]+\.[0-9A-Za-z_\-]+'),
      'eyJ***',
    )
    .replaceAllMapped(
      RegExp(
        r'(x-goog-api-key|api-key)(["\s:=]+)[^\s",}]+',
        caseSensitive: false,
      ),
      (m) => '${m[1]}${m[2]}***',
    );

/// Registo de erros no próprio aparelho (sem enviar nada para fora). O
/// utilizador copia-o em Definições > Sobre para mandar ao suporte.
class ErrorLog {
  ErrorLog({Future<Directory> Function()? directory, this.maxBytes = 200000})
    : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;
  final int maxBytes;
  Future<void> _writing = Future.value();

  Future<File> get _file async {
    final dir = await _directory();
    return File('${dir.path}${Platform.pathSeparator}erros.log');
  }

  /// Liga a captura de erros do Flutter e do Dart.
  void install({String version = ''}) {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      previous?.call(details);
      record(details.exception, details.stack, context: version);
    };
    final platformPrevious = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      record(error, stack, context: version);
      return platformPrevious?.call(error, stack) ?? true;
    };
  }

  /// Junta um erro ao registo (sem credenciais).
  Future<void> record(Object error, StackTrace? stack, {String context = ''}) {
    final lines = '$stack'.split('\n').where((l) => l.trim().isNotEmpty);
    final entry = scrubSecrets(
      '[${DateTime.now().toIso8601String()}]'
      '${context.isEmpty ? '' : ' v$context'} '
      '${Platform.operatingSystem}\n$error\n${lines.take(12).join('\n')}\n\n',
    );
    return _writing = _writing.then((_) async {
      try {
        final file = await _file;
        if (await file.exists() && await file.length() > maxBytes) {
          // Fica só a metade mais recente.
          final text = await file.readAsString();
          await file.writeAsString(text.substring(text.length ~/ 2));
        }
        await file.writeAsString(entry, mode: FileMode.append, flush: true);
      } catch (_) {}
    });
  }

  Future<String> read() async {
    await _writing;
    try {
      final file = await _file;
      return await file.exists() ? await file.readAsString() : '';
    } catch (_) {
      return '';
    }
  }

  Future<void> clear() async {
    await _writing;
    try {
      final file = await _file;
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}

final errorLog = ErrorLog();
