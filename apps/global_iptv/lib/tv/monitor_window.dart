import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import '../core/m3u.dart';
import 'mini_window.dart';

/// PC com vários monitores: cada canal pode abrir numa janela própria
/// (outra cópia da app), maximizada noutro monitor. A janela nova recebe os
/// canais por um ficheiro temporário, que lê e apaga logo ao arrancar
/// (os endereços levam o utilizador e a palavra-passe da conta).
const channelWindowFlag = '--canal';

/// Pedido para abrir uma janela de canal.
class ChannelWindowRequest {
  const ChannelWindowRequest({
    required this.channels,
    required this.index,
    this.bounds,
  });

  final List<PlaylistEntry> channels;
  final int index;

  /// Zona do monitor de destino (null = onde o sistema quiser).
  final Rect? bounds;

  Map<String, Object?> toJson() => {
    'index': index,
    'channels': [
      for (final c in channels)
        {'title': c.title, 'url': '${c.url}', 'logo': c.logo, 'epg': c.epgId},
    ],
    if (bounds case final b?) 'bounds': [b.left, b.top, b.width, b.height],
  };

  static ChannelWindowRequest? fromJson(Object? json) {
    if (json is! Map) return null;
    final list = json['channels'];
    if (list is! List) return null;
    final channels = <PlaylistEntry>[];
    for (final item in list) {
      if (item is! Map) continue;
      final url = Uri.tryParse('${item['url']}');
      if (url == null || !(url.isScheme('http') || url.isScheme('https'))) {
        continue;
      }
      channels.add(
        PlaylistEntry(
          title: '${item['title'] ?? ''}',
          url: url,
          logo: '${item['logo'] ?? ''}',
          epgId: item['epg']?.toString(),
        ),
      );
    }
    final index = json['index'];
    if (channels.isEmpty || index is! int || index < 0) return null;
    final b = json['bounds'];
    Rect? bounds;
    if (b is List && b.length == 4 && b.every((v) => v is num)) {
      final v = [for (final n in b) (n as num).toDouble()];
      bounds = Rect.fromLTWH(v[0], v[1], v[2], v[3]);
    }
    return ChannelWindowRequest(
      channels: channels,
      index: index.clamp(0, channels.length - 1),
      bounds: bounds,
    );
  }
}

/// Escolhe o monitor onde abrir: o primeiro que não tem esta janela.
/// Com um só monitor devolve null (abre numa janela normal).
Rect? pickOtherDisplay(List<Rect> displays, Rect current) {
  if (displays.length < 2) return null;
  final centre = current.center;
  for (final d in displays) {
    if (!d.contains(centre)) return d;
  }
  return null;
}

/// Lê o pedido passado por [channelWindowFlag] e apaga o ficheiro.
ChannelWindowRequest? readChannelWindowArgs(List<String> args) {
  final at = args.indexOf(channelWindowFlag);
  if (at < 0 || at + 1 >= args.length) return null;
  final file = File(args[at + 1]);
  try {
    final text = file.readAsStringSync();
    return ChannelWindowRequest.fromJson(jsonDecode(text));
  } catch (_) {
    return null;
  } finally {
    try {
      file.deleteSync();
    } catch (_) {}
  }
}

/// Coloca a janela nova no monitor pedido, maximizada.
Future<void> placeChannelWindow(ChannelWindowRequest request) async {
  final bounds = request.bounds;
  if (bounds != null) {
    await windowManager.setBounds(
      Rect.fromLTWH(bounds.left + 40, bounds.top + 40, 960, 540),
    );
    await windowManager.maximize();
  }
  await windowManager.show();
  await windowManager.focus();
}

/// Abre o canal [index] noutra janela, noutro monitor se houver.
Future<bool> openChannelWindow(List<PlaylistEntry> channels, int index) async {
  if (!MiniWindow.isDesktopWindow) return false;
  Rect? target;
  try {
    final displays = await screenRetriever.getAllDisplays();
    final rects = [
      for (final d in displays)
        (d.visiblePosition ?? Offset.zero) & (d.visibleSize ?? d.size),
    ];
    target = pickOtherDisplay(rects, await windowManager.getBounds());
  } catch (_) {}
  final file = File(
    '${Directory.systemTemp.path}${Platform.pathSeparator}'
    'global_iptv_canal_${DateTime.now().microsecondsSinceEpoch}.json',
  );
  await file.writeAsString(
    jsonEncode(
      ChannelWindowRequest(
        channels: channels,
        index: index,
        bounds: target,
      ).toJson(),
    ),
  );
  await Process.start(Platform.resolvedExecutable, [
    channelWindowFlag,
    file.path,
  ], mode: ProcessStartMode.detached);
  return true;
}

/// Para o multiview: null fora do PC (esconde o botão).
void Function(int)? otherMonitorOpener(List<PlaylistEntry> channels) =>
    MiniWindow.isDesktopWindow ? (i) => openChannelWindow(channels, i) : null;
