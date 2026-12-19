import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../l10n/strings.dart';
import 'downloads.dart';

/// Texto da notificação enquanto a app trabalha em segundo plano.
class KeepAliveStatus {
  const KeepAliveStatus(this.title, this.text);

  final String title, text;

  @override
  bool operator ==(Object other) =>
      other is KeepAliveStatus && other.title == title && other.text == text;

  @override
  int get hashCode => Object.hash(title, text);
}

/// O que mostrar com estas transferências/gravações; null se nada precisa
/// de a app viva (nada na fila nem a correr).
KeepAliveStatus? keepAliveStatusOf(List<DownloadItem> items, {DateTime? now}) {
  final time = (now ?? DateTime.now()).millisecondsSinceEpoch;
  DownloadItem? recording, download, scheduled;
  var pending = 0;
  for (final item in items) {
    if (item.state != DownloadState.running &&
        item.state != DownloadState.queued) {
      continue;
    }
    pending++;
    if (item.state == DownloadState.running) {
      if (item.isRecording) {
        recording ??= item;
      } else {
        download ??= item;
      }
    } else if (item.isRecording && (item.start ?? 0) > time) {
      if (scheduled == null || item.start! < scheduled.start!) {
        scheduled = item;
      }
    }
  }
  if (pending == 0) return null;
  String two(int v) => v.toString().padLeft(2, '0');
  if (recording != null) {
    final end = DateTime.fromMillisecondsSinceEpoch(recording.end!);
    return KeepAliveStatus(
      tr('A gravar: {0}', [recording.title]),
      tr('Até às {0}:{1}. Pode fechar a app.', [
        two(end.hour),
        two(end.minute),
      ]),
    );
  }
  if (download != null) {
    final fraction = download.fraction;
    return KeepAliveStatus(
      tr('A descarregar: {0}', [download.title]),
      fraction == null
          ? tr('Pode fechar a app.')
          : tr('{0}% · Pode fechar a app.', [(fraction * 100).floor()]),
    );
  }
  if (scheduled != null) {
    final start = DateTime.fromMillisecondsSinceEpoch(scheduled.start!);
    return KeepAliveStatus(
      tr('Gravação agendada: {0}', [scheduled.title]),
      tr('Começa às {0}:{1}. Pode fechar a app.', [
        two(start.hour),
        two(start.minute),
      ]),
    );
  }
  return KeepAliveStatus(
    tr('Transferências na fila'),
    tr('{0} por descarregar. Pode fechar a app.', [pending]),
  );
}

/// Android: liga o serviço com notificação enquanto há gravações ou
/// transferências, para continuarem com a app fechada.
class BackgroundKeeper {
  BackgroundKeeper(
    this.manager, {
    this.onHostClosed,
    this.extra,
    this.extraStatus,
  });

  final DownloadManager manager;

  /// Outra razão para ficar viva (ex.: música a tocar) e o texto dela.
  final Listenable? extra;
  final KeepAliveStatus? Function()? extraStatus;

  /// A app foi fechada com o serviço ligado: fechar o leitor.
  final void Function()? onHostClosed;

  static const _channel = MethodChannel('global_iptv/background');
  KeepAliveStatus? _sent;
  DateTime _lastUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _tick;

  void start() {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'hostClosed') onHostClosed?.call();
    });
    manager.addListener(_changed);
    extra?.addListener(_changed);
    // Atualiza a percentagem e passa de "agendada" a "a gravar".
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => _changed());
    _changed();
  }

  void dispose() {
    manager.removeListener(_changed);
    extra?.removeListener(_changed);
    _tick?.cancel();
  }

  void _changed() {
    final status = keepAliveStatusOf(manager.items) ?? extraStatus?.call();
    if (status == _sent) return;
    final now = DateTime.now();
    // A percentagem muda muito: no máximo uma atualização a cada 5 s.
    if (status != null &&
        _sent != null &&
        status.title == _sent!.title &&
        now.difference(_lastUpdate) < const Duration(seconds: 5)) {
      return;
    }
    _sent = status;
    _lastUpdate = now;
    unawaited(
      (status == null
              ? _channel.invokeMethod<void>('stop')
              : _channel.invokeMethod<void>('start', {
                  'title': status.title,
                  'text': status.text,
                }))
          .catchError((Object _) {}),
    );
  }
}
