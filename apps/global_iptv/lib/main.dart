import 'dart:async';

// media_kit_video ainda usa os widgets Material do SDK; migrar em conjunto.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'core/m3u.dart';
import 'operator/activation_api.dart';
import 'operator/operator_config.dart';
import 'operator/operator_gate.dart';
import 'operator/session_store.dart';
import 'xtream_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(GlobalIptv(config: OperatorConfig.fromEnvironment()));
}

/// Cria o cliente do portal; devolve `null` se a configuração for inválida.
ActivationApi? _portalApi(OperatorConfig config) {
  if (!config.hasPortal) return null;
  try {
    return HttpActivationApi(
      portalUrl: config.portalUrl,
      allowInsecure: config.devTools,
    );
  } on ActivationException {
    return null;
  }
}

void _play(BuildContext context, String title, Uri url) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    builder: (_) => PlayerScreen(
      entry: PlaylistEntry(title: title, url: url),
    ),
  ),
);

class GlobalIptv extends StatelessWidget {
  const GlobalIptv({super.key, required this.config, this.api, this.store});
  final OperatorConfig config;

  /// Substituíveis nos testes.
  final ActivationApi? api;
  final SessionStore? store;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'GLOBAL IPTV',
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      scaffoldBackgroundColor: const Color(0xff090e1c),
      colorScheme: const ColorScheme.dark(
        primary: Color(0xffa77cff),
        surface: Color(0xff151b2d),
      ),
    ),
    home: OperatorGate(
      config: config,
      api: api ?? _portalApi(config),
      store: store ?? SessionStore(),
      devToolsBuilder: (_) => const HomeScreen(),
      homeBuilder: (context, session, accountMenu) => XtreamScreen(
        key: ValueKey('${session.service.server}|${session.service.username}'),
        fixedSource: session.service.toSource(config.operatorName),
        actions: [accountMenu],
        onPlay: _play,
      ),
    ),
  );
}

/// Ecrã do protótipo genérico (M3U e Xtream manual). Só acessível com
/// `GLOBAL_DEV_TOOLS=true`, para testes internos.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<PlaylistEntry> entries = [];
  String query = '';

  void playDemo() {
    final demo = PlaylistEntry(
      title: 'Vídeo de demonstração',
      url: Uri.parse(
        'https://test-videos.co.uk/vids/bigbuckbunny/mp4/h264/720/Big_Buck_Bunny_720_10s_1MB.mp4',
      ),
    );
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => PlayerScreen(entry: demo)),
    );
  }

  Future<void> addPlaylist() async {
    final input = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Adicionar lista M3U'),
        content: SizedBox(
          width: 560,
          child: TextField(
            controller: input,
            autofocus: true,
            minLines: 6,
            maxLines: 12,
            decoration: const InputDecoration(
              hintText: 'Cole aqui o conteúdo da sua lista M3U',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, input.text),
            child: const Text('Adicionar'),
          ),
        ],
      ),
    );
    if (!mounted || text == null) return;
    final parsed = parseM3u(text);
    if (parsed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foram encontradas entradas HTTP ou HTTPS válidas.',
          ),
        ),
      );
      return;
    }
    setState(() => entries = parsed);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Icon(
                      Icons.play_circle_outline,
                      color: Color(0xffa77cff),
                      size: 32,
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'GLOBAL',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                    const Text(
                      ' IPTV',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        color: Color(0xffa77cff),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => XtreamScreen(
                            onPlay: (context, title, url) => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => PlayerScreen(
                                  entry: PlaylistEntry(title: title, url: url),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.link),
                      label: const Text('Ligar Xtream'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: addPlaylist,
                      icon: const Icon(Icons.add),
                      label: const Text('Adicionar lista'),
                    ),
                  ],
                ),
                const SizedBox(height: 52),
                Text(
                  'A sua televisão,\nà sua maneira.',
                  style: Theme.of(context).textTheme.displayMedium?.copyWith(
                    fontFamily: 'Georgia',
                    fontWeight: FontWeight.w600,
                    height: 1.08,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Reúna os seus canais num só lugar.',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: const Color(0xffb6bfd3),
                  ),
                ),
                const SizedBox(height: 42),
                Text(
                  'TV em direto',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                if (entries.isNotEmpty) ...[
                  TextField(
                    onChanged: (value) =>
                        setState(() => query = value.trim().toLowerCase()),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Pesquisar canais',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                Expanded(
                  child: entries.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'Adicione uma lista M3U para começar.',
                                style: TextStyle(
                                  color: Color(0xffb6bfd3),
                                  fontSize: 17,
                                ),
                              ),
                              const SizedBox(height: 16),
                              OutlinedButton.icon(
                                onPressed: playDemo,
                                icon: const Icon(Icons.play_arrow),
                                label: const Text('Ver vídeo de demonstração'),
                              ),
                            ],
                          ),
                        )
                      : Builder(
                          builder: (context) {
                            final visible = entries
                                .where(
                                  (entry) =>
                                      entry.title.toLowerCase().contains(query),
                                )
                                .toList(growable: false);
                            if (visible.isEmpty) {
                              return const Center(
                                child: Text('Nenhum canal encontrado.'),
                              );
                            }
                            return ListView.separated(
                              itemCount: visible.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final entry = visible[index];
                                return ListTile(
                                  leading: const Icon(Icons.live_tv),
                                  title: Text(entry.title),
                                  trailing: const Icon(Icons.play_arrow),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          PlayerScreen(entry: entry),
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.entry});
  final PlaylistEntry entry;
  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final player = Player();
  late final controller = VideoController(player);
  StreamSubscription<String>? errors;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    errors = player.stream.error.listen((_) {
      if (mounted) setState(() => failed = true);
    });
    unawaited(
      player.open(Media(widget.entry.url.toString())).catchError((Object _) {
        if (mounted) setState(() => failed = true);
      }),
    );
  }

  @override
  void dispose() {
    unawaited(errors?.cancel());
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.entry.title)),
    body: failed
        ? const Center(
            child: Text(
              'Não foi possível reproduzir este conteúdo. Verifique a fonte e a ligação.',
            ),
          )
        : Center(child: Video(controller: controller)),
  );
}
