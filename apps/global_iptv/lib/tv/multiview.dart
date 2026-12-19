import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../core/m3u.dart';
import '../core/player_factory.dart';
import 'desktop_fullscreen.dart';
import 'focus_visuals.dart';
import 'mobile_fullscreen.dart';
import '../l10n/strings.dart';

/// Vídeo de um quadro do multiview (nos testes troca-se por um falso).
typedef MultiViewVideoBuilder =
    Widget Function(PlaylistEntry channel, bool muted);

/// Ligações que a conta declara, quando o multiview está a usar mais do
/// que isso; `null` quando está dentro do limite ou o limite é desconhecido
/// (M3U ou servidor que não diz). Muitos fornecedores não aplicam o limite,
/// por isso a app só avisa e nunca bloqueia.
int? multiViewOverLimit(int? maxConnections, int inUse) {
  if (maxConnections == null || maxConnections <= 0) return null;
  return inUse > maxConnections ? maxConnections : null;
}

/// Multiview: 2 ou 4 canais em direto ao mesmo tempo (ex.: jogos à mesma
/// hora). Só um quadro tem som; OK/clique escolhe-o. Cada quadro é uma
/// ligação ao servidor: acima do limite da conta só avisa.
class MultiViewScreen extends StatefulWidget {
  const MultiViewScreen({
    super.key,
    required this.channels,
    required this.initial,
    this.maxConnections,
    this.onFullScreen,
    this.onOtherMonitor,
    this.videoBuilder,
  });

  final List<PlaylistEntry> channels;

  /// Índices (em [channels]) dos canais que abrem logo.
  final List<int> initial;

  /// Ligações permitidas pela conta (user_info.max_connections).
  final int? maxConnections;

  /// Abre o canal em ecrã inteiro (fecha o multiview antes).
  final void Function(int channelIndex)? onFullScreen;

  /// PC com vários monitores: abre o canal noutro monitor.
  final void Function(int channelIndex)? onOtherMonitor;

  final MultiViewVideoBuilder? videoBuilder;

  @override
  State<MultiViewScreen> createState() => MultiViewScreenState();
}

class MultiViewScreenState extends State<MultiViewScreen> {
  late int layout = widget.initial.length > 2 ? 4 : 2;
  late final List<int?> slots = [
    for (var i = 0; i < 4; i++)
      i < widget.initial.length ? widget.initial[i] : null,
  ];
  int focused = 0, audio = 0;
  late final focusNodes = [
    for (var i = 0; i < 4; i++) FocusNode(debugLabel: 'quadro $i'),
  ];

  /// Quadros visíveis (2 ou 4).
  int get visible => layout;

  /// Canais a tocar ao mesmo tempo (cada um é uma ligação).
  int get inUse => [
    for (var i = 0; i < visible; i++)
      if (slots[i] != null) i,
  ].length;

  @override
  void initState() {
    super.initState();
    unawaited(desktopFullScreen.hold());
    unawaited(mobileFullScreen.hold());
  }

  @override
  void dispose() {
    unawaited(desktopFullScreen.release());
    unawaited(mobileFullScreen.release());
    for (final node in focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void setLayout(int value) => setState(() {
    layout = value;
    if (focused >= visible) focused = 0;
    if (audio >= visible) audio = 0;
  });

  Future<void> pick(int slot) async {
    final chosen = await showChannelPicker(context, widget.channels);
    if (chosen == null || !mounted) return;
    setState(() {
      slots[slot] = chosen;
      focused = slot;
      if (slots[audio] == null) audio = slot;
    });
    focusNodes[slot].requestFocus();
  }

  void remove(int slot) => setState(() {
    slots[slot] = null;
    if (audio == slot) {
      final other = slots.indexWhere((s) => s != null);
      audio = other < 0 ? 0 : other;
    }
  });

  void onTileTap(int slot) {
    if (slots[slot] == null) {
      unawaited(pick(slot));
    } else {
      setState(() {
        audio = slot;
        focused = slot;
      });
    }
  }

  Widget tile(int slot) {
    final index = slots[slot];
    final channel = index == null ? null : widget.channels[index];
    final isFocused = focused == slot,
        hasAudio = audio == slot && channel != null;
    final Widget content = channel == null
        ? const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add_circle_outline, size: 48),
                SizedBox(height: 8),
                Text('Adicionar canal'),
              ],
            ),
          )
        : Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: Colors.black,
                child:
                    widget.videoBuilder?.call(channel, !hasAudio) ??
                    MultiViewTileVideo(
                      key: ValueKey(channel.url),
                      channel: channel,
                      muted: !hasAudio,
                    ),
              ),
              Positioned(
                left: 8,
                top: 8,
                child: Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(
                    hasAudio ? Icons.volume_up : Icons.volume_off,
                    size: 16,
                  ),
                  label: Text(channel.title),
                ),
              ),
            ],
          );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.contextMenu): () =>
            unawaited(pick(slot)),
        const SingleActivator(LogicalKeyboardKey.keyM): () =>
            unawaited(pick(slot)),
      },
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Material(
          color: const Color(0xff0d1424),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: isFocused ? tvAccent : Colors.white12,
              width: isFocused ? 3 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('quadro-$slot'),
            focusNode: focusNodes[slot],
            autofocus: slot == 0,
            onFocusChange: (has) {
              if (has) setState(() => focused = slot);
            },
            onTap: () => onTileTap(slot),
            onLongPress: () => unawaited(pick(slot)),
            onSecondaryTap: () => unawaited(pick(slot)),
            child: content,
          ),
        ),
      ),
    );
  }

  Widget grid() {
    final tiles = [for (var i = 0; i < visible; i++) tile(i)];
    if (visible <= 2) {
      return Row(children: [for (final t in tiles) Expanded(child: t)]);
    }
    return Column(
      children: [
        for (var row = 0; row < (visible + 1) ~/ 2; row++)
          Expanded(
            child: Row(
              children: [
                for (var col = 0; col < 2; col++)
                  Expanded(
                    child: row * 2 + col < visible
                        ? tiles[row * 2 + col]
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget actions() {
    final index = slots[focused];
    final full = widget.onFullScreen, other = widget.onOtherMonitor;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            tr('Quadro {0}:', [focused + 1]),
            style: const TextStyle(color: Colors.white70),
          ),
          FilledButton.tonalIcon(
            onPressed: () => unawaited(pick(focused)),
            icon: const Icon(Icons.swap_horiz),
            label: Text(index == null ? 'Escolher canal' : 'Trocar canal'),
          ),
          if (index != null) ...[
            OutlinedButton.icon(
              onPressed: audio == focused
                  ? null
                  : () => setState(() => audio = focused),
              icon: const Icon(Icons.volume_up),
              label: Text(tr('Som deste')),
            ),
            if (full != null)
              OutlinedButton.icon(
                onPressed: () => full(index),
                icon: const Icon(Icons.fullscreen),
                label: Text(tr('Ecrã inteiro')),
              ),
            if (other != null)
              OutlinedButton.icon(
                onPressed: () {
                  remove(focused);
                  other(index);
                },
                icon: const Icon(Icons.desktop_windows_outlined),
                label: Text(tr('Noutro monitor')),
              ),
            OutlinedButton.icon(
              onPressed: () => remove(focused),
              icon: const Icon(Icons.close),
              label: Text(tr('Fechar')),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(tr('Multiview')),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: SegmentedButton<int>(
            segments: [
              ButtonSegment(value: 2, label: Text(tr('2 canais'))),
              ButtonSegment(value: 4, label: Text(tr('4 canais'))),
            ],
            selected: {layout},
            onSelectionChanged: (s) => setLayout(s.first),
          ),
        ),
      ],
    ),
    body: Column(
      children: [
        if (multiViewOverLimit(widget.maxConnections, inUse) case final max?)
          Padding(
            key: const Key('aviso-ligacoes'),
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.amber,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr(
                      'A sua conta declara {0} ligação(ões) e está a ver {1} canais. Se algum quadro parar, o fornecedor está a aplicar o limite.',
                      [max, inUse],
                    ),
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
              ],
            ),
          ),
        Expanded(child: grid()),
        actions(),
      ],
    ),
  );
}

/// Quadro com o vídeo de um canal (a sua própria ligação).
class MultiViewTileVideo extends StatefulWidget {
  const MultiViewTileVideo({
    super.key,
    required this.channel,
    required this.muted,
  });

  final PlaylistEntry channel;
  final bool muted;

  @override
  State<MultiViewTileVideo> createState() => _MultiViewTileVideoState();
}

class _MultiViewTileVideoState extends State<MultiViewTileVideo> {
  late final player = createPlayer(vod: false);
  late final controller = VideoController(player);
  StreamSubscription<String>? errors;
  Timer? retry;
  int attempts = 0;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    errors = player.stream.error.listen((_) => onError());
    unawaited(player.setVolume(widget.muted ? 0 : 100));
    open();
  }

  void open() => unawaited(player.open(Media(widget.channel.url.toString())));

  /// Religa até 3 vezes; depois mostra o aviso no quadro.
  void onError() {
    if (!mounted || retry?.isActive == true) return;
    if (attempts >= 3) {
      setState(() => failed = true);
      return;
    }
    attempts++;
    retry = Timer(Duration(seconds: 2 * attempts), () {
      if (mounted) open();
    });
  }

  @override
  void didUpdateWidget(MultiViewTileVideo old) {
    super.didUpdateWidget(old);
    if (old.muted != widget.muted) {
      unawaited(player.setVolume(widget.muted ? 0 : 100));
    }
  }

  @override
  void dispose() {
    retry?.cancel();
    unawaited(errors?.cancel());
    unawaited(player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => failed
      ? Center(
          child: Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              tr(
                'Sem sinal neste quadro. Se os outros funcionam, a conta pode não permitir mais ligações.',
              ),
              textAlign: TextAlign.center,
            ),
          ),
        )
      : Video(controller: controller, controls: NoVideoControls);
}

/// Lista de canais com pesquisa para escolher o canal de um quadro.
Future<int?> showChannelPicker(
  BuildContext context,
  List<PlaylistEntry> channels,
) => showDialog<int>(
  context: context,
  builder: (context) => ChannelPickerDialog(channels: channels),
);

class ChannelPickerDialog extends StatefulWidget {
  const ChannelPickerDialog({super.key, required this.channels});

  final List<PlaylistEntry> channels;

  @override
  State<ChannelPickerDialog> createState() => _ChannelPickerDialogState();
}

class _ChannelPickerDialogState extends State<ChannelPickerDialog> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final q = query.trim().toLowerCase();
    final matches = [
      for (var i = 0; i < widget.channels.length; i++)
        if (q.isEmpty || widget.channels[i].title.toLowerCase().contains(q)) i,
    ];
    return AlertDialog(
      title: Text(tr('Escolher canal')),
      content: SizedBox(
        width: 420,
        height: 480,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: tr('Procurar canal'),
              ),
              onChanged: (value) => setState(() => query = value),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: matches.isEmpty
                  ? Center(child: Text(tr('Nenhum canal encontrado.')))
                  : ListView.builder(
                      itemCount: matches.length,
                      itemBuilder: (context, i) {
                        final index = matches[i];
                        return ListTile(
                          dense: true,
                          leading: Text('${index + 1}'),
                          title: Text(widget.channels[index].title),
                          onTap: () => Navigator.of(context).pop(index),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('Cancelar')),
        ),
      ],
    );
  }
}
