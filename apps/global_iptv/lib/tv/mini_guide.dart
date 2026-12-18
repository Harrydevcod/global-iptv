// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/epg.dart';
import 'poster_grid.dart';
import '../core/m3u.dart';
import '../l10n/strings.dart';

/// Cache do guia por canal, para não pedir o EPG a cada zapping.
/// O guia nunca bloqueia a imagem: é sempre pedido em segundo plano.
class EpgCache {
  EpgCache({this.ttl = const Duration(minutes: 15)});
  final Duration ttl;
  final _entries = <String, (DateTime, List<EpgProgram>)>{};

  static String keyOf(PlaylistEntry channel) =>
      channel.epgId ?? channel.url.toString();

  /// Guia em cache ainda válido, sem pedir à rede.
  List<EpgProgram>? peek(PlaylistEntry channel, DateTime now) {
    final hit = _entries[keyOf(channel)];
    if (hit == null || now.difference(hit.$1) > ttl) return null;
    // Se o último programa já acabou, o guia está velho.
    if (hit.$2.isNotEmpty && !hit.$2.last.end.isAfter(now.toUtc())) {
      return null;
    }
    return hit.$2;
  }

  /// Guarda um resultado (ex.: lista vazia após falha, para não insistir).
  void put(PlaylistEntry channel, List<EpgProgram> programs, DateTime now) =>
      _entries[keyOf(channel)] = (now, programs);

  Future<List<EpgProgram>> get(
    PlaylistEntry channel,
    EpgLoader loader,
    DateTime now,
  ) async {
    final cached = peek(channel, now);
    if (cached != null) return cached;
    final programs = await loader(channel);
    _entries[keyOf(channel)] = (now, programs);
    return programs;
  }
}

/// Faixa sobre o vídeo com número, nome do canal e "agora / a seguir".
class MiniGuide extends StatelessWidget {
  const MiniGuide({
    super.key,
    required this.title,
    required this.programs,
    required this.now,
    this.number,
    this.logo = '',
  });

  final String title;
  final String logo;
  final int? number;
  final List<EpgProgram> programs;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final (current, next) = nowAndNext(programs, now);
    const muted = TextStyle(fontSize: 17, color: Color(0xffb6bfd3));
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xdd090e1c),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xffa77cff)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (logo.isNotEmpty) ...[
                    ChannelLogo(url: logo, size: 44),
                    const SizedBox(width: 12),
                  ],
                  Flexible(
                    child: Text(
                      [if (number != null) '$number', title].join('  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              if (current != null) ...[
                const SizedBox(height: 8),
                Text(
                  tr('Agora  {0}–{1}  {2}', [
                    formatLocalTime(current.start),
                    formatLocalTime(current.end),
                    current.title,
                  ]),
                  style: const TextStyle(fontSize: 18),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: 320,
                  child: LinearProgressIndicator(
                    value: current.progress(now),
                    minHeight: 4,
                    color: const Color(0xffa77cff),
                    backgroundColor: const Color(0x33ffffff),
                  ),
                ),
              ],
              if (next != null) ...[
                const SizedBox(height: 6),
                Text(
                  tr('A seguir  {0}  {1}', [
                    formatLocalTime(next.start),
                    next.title,
                  ]),
                  style: muted,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (current == null && next == null && programs.isEmpty)
                Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    tr('Guia indisponível para este canal'),
                    style: muted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
