// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'core/xtream.dart';

class XtreamScreen extends StatefulWidget {
  const XtreamScreen({super.key, required this.onPlay});
  final void Function(BuildContext context, String title, Uri url) onPlay;
  @override
  State<XtreamScreen> createState() => _XtreamScreenState();
}

class _XtreamScreenState extends State<XtreamScreen> {
  final sourceName = TextEditingController();
  final server = TextEditingController();
  final username = TextEditingController();
  final password = TextEditingController();
  XtreamClient? client;
  String? error;
  bool loading = false;
  int tab = 0;
  String query = '';
  String catalogName = 'Catálogo Xtream';
  List<List<XtreamItem>> catalog = [[], [], []];

  Future<void> login() async {
    if (server.text.trim().isEmpty ||
        username.text.trim().isEmpty ||
        password.text.isEmpty) {
      setState(
        () => error = 'Preencha o servidor, o utilizador e a palavra-passe.',
      );
      return;
    }
    XtreamClient? pending;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      pending = XtreamClient(
        server: server.text,
        username: username.text.trim(),
        password: password.text,
      );
      await pending.authenticate();
      final data = <List<XtreamItem>>[];
      for (final kind in XtreamKind.values) {
        data.add(await pending.load(kind));
      }
      if (!mounted) {
        pending.close();
        return;
      }
      setState(() {
        client = pending;
        catalog = data;
        final name = sourceName.text.trim();
        catalogName = name.isEmpty ? 'Catálogo Xtream' : name;
        loading = false;
      });
      password.clear();
    } on XtreamException catch (e) {
      pending?.close();
      if (mounted) {
        setState(() {
          error = e.message;
          loading = false;
        });
      }
    } catch (_) {
      pending?.close();
      if (mounted) {
        setState(() {
          error = 'Não foi possível carregar o catálogo.';
          loading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    client?.close();
    sourceName.dispose();
    server.dispose();
    username.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(client == null ? 'Ligar Xtream' : catalogName)),
    body: client == null ? loginView() : catalogView(),
  );

  Widget loginView() => Center(
    child: SingleChildScrollView(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Ligue o seu provedor',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              const Text(
                'Introduza os dados fornecidos pelo seu provedor. As credenciais são mantidas apenas durante esta sessão.',
              ),
              const SizedBox(height: 24),
              TextField(
                controller: sourceName,
                enabled: !loading,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'Nome da fonte (opcional)',
                  hintText: 'Ex.: Sala ou Provedor principal',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: server,
                enabled: !loading,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Servidor',
                  hintText: 'https://servidor:porta',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: username,
                enabled: !loading,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'Utilizador',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: password,
                enabled: !loading,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                onSubmitted: (_) {
                  if (!loading) login();
                },
                decoration: const InputDecoration(
                  labelText: 'Palavra-passe',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Use HTTPS quando disponível. Em HTTP, os dados podem ser lidos na rede.',
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, style: const TextStyle(color: Colors.redAccent)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: loading ? null : login,
                child: Text(loading ? 'A ligar…' : 'Ligar'),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget catalogView() {
    final visible = catalog[tab]
        .where((item) => item.name.toLowerCase().contains(query))
        .toList(growable: false);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('TV em direto')),
              ButtonSegment(value: 1, label: Text('Filmes')),
              ButtonSegment(value: 2, label: Text('Séries')),
            ],
            selected: {tab},
            onSelectionChanged: (value) => setState(() => tab = value.first),
          ),
          const SizedBox(height: 16),
          TextField(
            onChanged: (value) =>
                setState(() => query = value.trim().toLowerCase()),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Pesquisar no catálogo',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: visible.isEmpty
                ? const Center(child: Text('Não há conteúdos para mostrar.'))
                : ListView.builder(
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final item = visible[index];
                      return ListTile(
                        title: Text(item.name),
                        leading: Icon(
                          tab == 0
                              ? Icons.live_tv
                              : tab == 1
                              ? Icons.movie_outlined
                              : Icons.video_library_outlined,
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          if (item.kind == XtreamKind.series) {
                            Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => EpisodesScreen(
                                  client: client!,
                                  series: item,
                                  onPlay: widget.onPlay,
                                ),
                              ),
                            );
                          } else {
                            play(item);
                          }
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void play(XtreamItem item) {
    try {
      widget.onPlay(context, item.name, client!.stream(item));
    } on XtreamException catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}

class EpisodesScreen extends StatelessWidget {
  const EpisodesScreen({
    super.key,
    required this.client,
    required this.series,
    required this.onPlay,
  });
  final XtreamClient client;
  final XtreamItem series;
  final void Function(BuildContext, String, Uri) onPlay;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(series.name)),
    body: FutureBuilder<Map<String, List<XtreamItem>>>(
      future: client.episodes(series.id),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const Center(
            child: Text('Não foi possível carregar os episódios.'),
          );
        }
        final groups = snapshot.data ?? {};
        if (groups.isEmpty) {
          return const Center(child: Text('Não há episódios disponíveis.'));
        }
        final seasons = groups.keys.toList()
          ..sort(
            (a, b) => (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0),
          );
        return ListView(
          children: [
            for (final season in seasons)
              ExpansionTile(
                title: Text('Temporada $season'),
                children: [
                  for (final item in groups[season]!)
                    ListTile(
                      title: Text(item.name),
                      trailing: const Icon(Icons.play_arrow),
                      onTap: () {
                        try {
                          onPlay(context, item.name, client.stream(item));
                        } on XtreamException catch (e) {
                          ScaffoldMessenger.of(
                            context,
                          ).showSnackBar(SnackBar(content: Text(e.message)));
                        }
                      },
                    ),
                ],
              ),
          ],
        );
      },
    ),
  );
}
