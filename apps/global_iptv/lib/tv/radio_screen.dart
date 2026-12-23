import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/audio_session.dart';
import '../core/profile_scope.dart';
import '../core/category_info.dart';
import '../core/radio.dart';
import '../core/user_country.dart';
import '../l10n/strings.dart';
import 'audio_player_screen.dart';

class RadioScreen extends StatefulWidget {
  const RadioScreen({super.key, this.directory, this.store, this.session});
  final RadioDirectory? directory;
  final RadioStore? store;
  final AudioSession? session;
  @override
  State<RadioScreen> createState() => _RadioScreenState();
}

class _RadioScreenState extends State<RadioScreen> {
  late final RadioDirectory directory = widget.directory ?? RadioDirectory();
  late final RadioStore store = widget.store ?? RadioStore();
  final name = TextEditingController();
  final tag = TextEditingController();
  String country = userCountry.or('CV');
  bool favoritesOnly = false, loading = true, offline = false;
  List<RadioStation> stations = [];
  int generation = 0;

  @override
  void initState() {
    super.initState();
    if (!kidsProfileActive) unawaited(init());
  }

  Future<void> init() async {
    await store.load();
    if (mounted) await search();
  }

  String get key => '$country|${name.text.trim()}|${tag.text.trim()}';
  Future<void> search() async {
    final request = ++generation;
    final requestKey = key;
    setState(() {
      loading = true;
      offline = false;
      favoritesOnly = false;
    });
    try {
      final found = await directory.search(
        country: country,
        name: name.text,
        tag: tag.text,
      );
      if (!mounted || request != generation) return;
      setState(() {
        stations = found;
        loading = false;
      });
      store.cached = found;
      store.cacheKey = requestKey;
      try {
        await store.save();
      } catch (_) {
        /* A pesquisa continua utilizável. */
      }
    } catch (_) {
      if (!mounted || request != generation) return;
      setState(() {
        stations = store.cacheKey == requestKey ? store.cached : [];
        offline = true;
        loading = false;
      });
    }
  }

  Future<void> play(RadioStation station) async {
    try {
      await (widget.session ?? audioSession).playQueue([station.toTrack()], 0);
      if (mounted) {
        await NowPlayingScreen.open(context, session: widget.session);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Não foi possível abrir esta rádio.'))),
        );
      }
    }
  }

  @override
  void dispose() {
    generation++;
    name.dispose();
    tag.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (kidsProfileActive) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('Rádio'))),
        body: Center(child: Text(tr('Rádio indisponível no perfil Crianças.'))),
      );
    }
    final shown = favoritesOnly ? store.favorites : stations;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Rádio'))),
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
                    tr('Rádios do mundo'),
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 200,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: country,
                          decoration: InputDecoration(labelText: tr('País')),
                          items: [
                            DropdownMenuItem(
                              value: 'CV',
                              child: Text(tr('Cabo Verde')),
                            ),
                            DropdownMenuItem(
                              value: 'PT',
                              child: Text(tr('Portugal')),
                            ),
                            DropdownMenuItem(
                              value: 'BR',
                              child: Text(tr('Brasil')),
                            ),
                            DropdownMenuItem(
                              value: 'AO',
                              child: Text(tr('Angola')),
                            ),
                            DropdownMenuItem(
                              value: 'MZ',
                              child: Text(tr('Moçambique')),
                            ),
                            if (!const [
                              'CV', 'PT', 'BR', 'AO', 'MZ', '', //
                            ].contains(userCountry.code))
                              DropdownMenuItem(
                                value: userCountry.code,
                                child: Text(
                                  countryByCode(userCountry.code)?.name ??
                                      userCountry.code,
                                ),
                              ),
                            DropdownMenuItem(
                              value: '',
                              child: Text(tr('Todos os países')),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => country = v);
                              unawaited(search());
                            }
                          },
                        ),
                      ),
                      SizedBox(
                        width: 220,
                        child: TextField(
                          controller: name,
                          decoration: InputDecoration(
                            labelText: tr('Pesquisar rádio'),
                          ),
                          onSubmitted: (_) => search(),
                        ),
                      ),
                      SizedBox(
                        width: 180,
                        child: TextField(
                          controller: tag,
                          decoration: InputDecoration(labelText: tr('Género')),
                          onSubmitted: (_) => search(),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: search,
                        icon: const Icon(Icons.search),
                        label: Text(tr('Pesquisar')),
                      ),
                      FilterChip(
                        label: Text(tr('Favoritas')),
                        selected: favoritesOnly,
                        onSelected: (v) => setState(() => favoritesOnly = v),
                      ),
                    ],
                  ),
                  if (offline && !favoritesOnly)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        tr(
                          'Diretório indisponível. A mostrar resultados guardados, se existirem.',
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: loading && !favoritesOnly
                        ? const Center(child: CircularProgressIndicator())
                        : shown.isEmpty
                        ? Center(child: Text(tr('Nenhuma rádio encontrada.')))
                        : ListView.builder(
                            itemCount: shown.length,
                            itemBuilder: (context, index) {
                              final station = shown[index];
                              return Card(
                                child: ListTile(
                                  key: ValueKey('radio-${station.id}'),
                                  autofocus: index == 0,
                                  leading: const CircleAvatar(
                                    child: Icon(Icons.radio),
                                  ),
                                  title: Text(station.name),
                                  subtitle: Text(
                                    [
                                      station.country,
                                      station.tags,
                                    ].where((s) => s.isNotEmpty).join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onTap: () => play(station),
                                  trailing: IconButton(
                                    tooltip: tr(
                                      store.isFavorite(station)
                                          ? 'Remover dos favoritos'
                                          : 'Adicionar aos favoritos',
                                    ),
                                    icon: Icon(
                                      store.isFavorite(station)
                                          ? Icons.star
                                          : Icons.star_border,
                                    ),
                                    onPressed: () async {
                                      try {
                                        await store.toggle(station);
                                        if (mounted) setState(() {});
                                      } catch (_) {
                                        if (mounted) {
                                          ScaffoldMessenger.of(
                                            this.context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                tr(
                                                  'Não foi possível guardar o favorito.',
                                                ),
                                              ),
                                            ),
                                          );
                                        }
                                      }
                                    },
                                  ),
                                ),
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
