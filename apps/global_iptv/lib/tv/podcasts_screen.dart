import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/audio_session.dart';
import '../core/podcasts.dart';
import '../core/profile_scope.dart';
import '../l10n/strings.dart';
import 'audio_player_screen.dart';

class PodcastsScreen extends StatefulWidget {
  const PodcastsScreen({super.key, this.directory, this.store, this.session});
  final PodcastDirectory? directory;
  final PodcastStore? store;
  final AudioSession? session;
  @override
  State<PodcastsScreen> createState() => _PodcastsScreenState();
}

class _PodcastsScreenState extends State<PodcastsScreen> {
  late final directory = widget.directory ?? PodcastDirectory();
  late final store = widget.store ?? PodcastStore();
  late final Future<void> ready = store.load();
  final address = TextEditingController();
  final query = TextEditingController();
  PodcastFeed? feed;
  List<PodcastSearchResult>? results;
  bool loading = false;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    if (!kidsProfileActive) unawaited(_load());
  }

  Future<void> _load() async {
    await ready;
    if (mounted) setState(() {});
  }

  Future<void> openFeed(String url, {bool save = false}) async {
    final request = ++generation;
    setState(() => loading = true);
    try {
      await ready;
      final result = await directory.fetch(url);
      if (!mounted || request != generation) return;
      if (save) await store.add(result);
      if (!mounted || request != generation) return;
      setState(() {
        feed = result;
        results = null;
        loading = false;
      });
    } catch (_) {
      if (!mounted || request != generation) return;
      setState(() => loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Não foi possível abrir o podcast. Verifique o endereço RSS.'),
          ),
        ),
      );
    }
  }

  Future<void> search() async {
    if (query.text.trim().isEmpty) return;
    final request = ++generation;
    setState(() {
      loading = true;
      feed = null;
      results = null;
    });
    try {
      final found = await directory.search(query.text);
      if (!mounted || request != generation) return;
      setState(() {
        results = found;
        loading = false;
      });
    } catch (_) {
      if (!mounted || request != generation) return;
      setState(() {
        loading = false;
        results = [];
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Não foi possível pesquisar podcasts.'))),
      );
    }
  }

  Future<void> play(PodcastEpisode episode) async {
    try {
      await (widget.session ?? audioSession).playQueue(
        [
          episode.toTrack(
            feed!.title,
            onProgress: (position, duration, done) {
              store.record(episode.url, position, duration, done);
              if (mounted) setState(() {});
            },
          ),
        ],
        0,
        audiobook: true,
        resume: store.resumeFor(episode.url),
      );
      if (mounted) {
        await NowPlayingScreen.open(context, session: widget.session);
        if (mounted) setState(() {});
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('Não foi possível reproduzir o episódio.')),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    generation++;
    address.dispose();
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (kidsProfileActive) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('Podcasts'))),
        body: Center(
          child: Text(tr('Podcasts indisponíveis no perfil Crianças.')),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr('Podcasts'))),
      bottomNavigationBar: AudioMiniBar(session: widget.session),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    tr('Os seus podcasts'),
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: query,
                          decoration: InputDecoration(
                            labelText: tr('Pesquisar podcasts'),
                          ),
                          onSubmitted: (_) => search(),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        onPressed: loading ? null : search,
                        icon: const Icon(Icons.search),
                        label: Text(tr('Pesquisar')),
                      ),
                    ],
                  ),
                  Text(
                    tr('Pesquisa no catálogo Apple Podcasts (Portugal).'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: address,
                          decoration: InputDecoration(
                            labelText: tr('Endereço RSS do podcast'),
                          ),
                          onSubmitted: (v) => openFeed(v, save: true),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        onPressed: loading
                            ? null
                            : () => openFeed(address.text, save: true),
                        child: Text(tr('Adicionar')),
                      ),
                    ],
                  ),
                  if (store.subscriptions.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final entry in store.subscriptions.entries)
                          InputChip(
                            label: Text(entry.value),
                            onPressed: () => openFeed(entry.key),
                            onDeleted: () async {
                              try {
                                await store.remove(entry.key);
                                if (mounted) {
                                  setState(() {
                                    if (feed?.url == entry.key) feed = null;
                                  });
                                }
                              } catch (_) {
                                if (mounted) {
                                  ScaffoldMessenger.of(
                                    this.context,
                                  ).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        tr(
                                          'Não foi possível guardar a alteração.',
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (feed != null)
                    Text(
                      feed!.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  Expanded(
                    child: loading
                        ? const Center(child: CircularProgressIndicator())
                        : results != null
                        ? results!.isEmpty
                              ? Center(
                                  child: Text(tr('Nenhum podcast encontrado.')),
                                )
                              : ListView.builder(
                                  itemCount: results!.length,
                                  itemBuilder: (context, index) {
                                    final item = results![index];
                                    return ListTile(
                                      autofocus: index == 0,
                                      leading: const Icon(Icons.podcasts),
                                      title: Text(item.title),
                                      subtitle: Text(item.author),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () =>
                                          openFeed(item.feedUrl, save: true),
                                    );
                                  },
                                )
                        : feed == null
                        ? Center(
                            child: Text(
                              tr('Adicione o endereço RSS de um podcast.'),
                            ),
                          )
                        : feed!.episodes.isEmpty
                        ? Center(child: Text(tr('Nenhum episódio encontrado.')))
                        : ListView.builder(
                            itemCount: feed!.episodes.length,
                            itemBuilder: (context, index) {
                              final episode = feed!.episodes[index];
                              return ListTile(
                                autofocus: index == 0,
                                leading: const Icon(Icons.podcasts),
                                title: Text(episode.title),
                                subtitle:
                                    store.resumeFor(episode.url) > Duration.zero
                                    ? Text(
                                        tr('Retomar em {0} min', [
                                          store
                                              .resumeFor(episode.url)
                                              .inMinutes,
                                        ]),
                                      )
                                    : null,
                                onTap: () => play(episode),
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
}
