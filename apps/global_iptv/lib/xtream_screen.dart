import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'core/catchup.dart';
import 'core/content_language.dart';
import 'core/channel_library.dart';
import 'core/downloads.dart';
import 'core/epg.dart';
import 'core/m3u.dart';
import 'core/my_list.dart';
import 'core/player_factory.dart';
import 'core/xtream.dart';
import 'core/catalog_cache.dart';
import 'core/category_info.dart';
import 'core/source_diagnostics.dart' show formatDuration;
import 'core/parental.dart';
import 'core/profile_scope.dart';
import 'core/source_store.dart';
import 'core/watch_progress.dart';
import 'tv/quick_switch.dart';
import 'tv/download_button.dart';
import 'tv/next_episode.dart';
import 'tv/channel_preview.dart';
import 'tv/epg_grid.dart';
import 'tv/epg_rows.dart';
import 'tv/group_organizer.dart';
import 'tv/guide_repository.dart';
import 'tv/home_widgets.dart';
import 'tv/pin_dialog.dart';
import 'tv/focus_visuals.dart';
import 'tv/catalog_loading.dart';
import 'tv/movie_browse.dart';
import 'tv/movie_details.dart';
import 'tv/poster_grid.dart';
import 'tv/phone_login_dialog.dart';
import 'tv/search_screen.dart';
import 'tv/tv_navigation.dart';
import 'tv/year_filter.dart';
import 'core/stream_quality.dart';
import 'tv/quality_badge.dart';
import 'tv/trailer_screen.dart';
import 'tv/featured_countries_dialog.dart' show featuredCountriesLabel;
import 'core/featured_prefs.dart';
import 'l10n/strings.dart';
import 'tv/brand.dart';
import 'core/recommend.dart';
import 'core/recap.dart';

/// Abre um episódio dentro da lista da série (para o "próximo episódio").
typedef EpisodesPlayer =
    void Function(
      BuildContext context,
      List<PlaylistEntry> episodes,
      int index,
    );

/// `initialSection` que abre logo a pesquisa.
const searchSection = 3;

class XtreamScreen extends StatefulWidget {
  const XtreamScreen({
    super.key,
    required this.onPlay,
    this.clientFactory,
    this.onPlayLive,
    this.library,
    this.onPlayEpisodes,
    this.progress,
    this.parental,
    this.initialSection,
    this.livePreview = true,
    this.previewVideoBuilder,
    this.movieBrowse = true,
    this.catalogCache,
    this.guideDir,
  });

  /// Só para testes: onde apagar a cópia do catálogo e do guia ao remover
  /// uma fonte (por defeito, as da app).
  final CatalogDiskCache? catalogCache;
  final Directory? guideDir;

  /// Filmes abrem com destaque e filas por categoria (estilo streaming).
  final bool movieBrowse;

  /// Pré-visualização dos canais ao lado da lista (ecrãs largos).
  final bool livePreview;

  /// Só para testes: vídeo falso na pré-visualização.
  final PreviewVideoBuilder? previewVideoBuilder;

  /// Secção a abrir logo que a conta fica ativa (0 direto, 1 filmes,
  /// 2 séries), a partir dos atalhos do ecrã inicial. Com uma só conta
  /// guardada, liga-a sem perguntar.
  final int? initialSection;

  /// Controlo parental (por defeito, o partilhado da app).
  final ParentalControl? parental;

  /// "Continuar a ver" (por defeito, o registo partilhado da app).
  final WatchProgress? progress;

  /// Opcional: abre um episódio com a lista da série (próximo episódio).
  final EpisodesPlayer? onPlayEpisodes;

  /// Favoritos e recentes (por defeito, a biblioteca partilhada da app).
  final ChannelLibrary? library;
  final void Function(BuildContext context, String title, Uri url) onPlay;

  /// Opcional: abre um canal em direto com a lista de canais visíveis,
  /// para trocar de canal no leitor. Sem isto, usa [onPlay].
  final void Function(
    BuildContext context,
    List<PlaylistEntry> channels,
    int index,
    EpgLoader epg,
  )?
  onPlayLive;
  final XtreamClient Function(String server, String username, String password)?
  clientFactory;
  @override
  State<XtreamScreen> createState() => _XtreamScreenState();
}

class _XtreamScreenState extends State<XtreamScreen> {
  final sourceName = TextEditingController();
  final server = TextEditingController();
  final username = TextEditingController();
  final password = TextEditingController();
  final store = SourceStore();
  List<SavedSource> sources = [];
  bool readingSources = true;
  bool showLogin = false;
  bool storageUnavailable = false;
  XtreamClient? client;
  String? error;
  bool loading = false;
  int? tab;
  late int? pendingSection = widget.initialSection;
  String query = '';
  String catalogName = tr('Catálogo Xtream');
  List<List<XtreamItem>?> catalog = [null, null, null];
  List<List<XtreamCategory>> categories = [[], [], []];
  final sectionLoading = [false, false, false];
  final sectionErrors = <String?>[null, null, null];
  final categoriesLoaded = [false, false, false];
  final requestVersion = [0, 0, 0];
  String? country;

  /// Filtro por ano de lançamento (filmes e séries).
  YearRange? yearFilter;

  /// "Todos os países" carregado no ecrã: ignora a escolha de Definições
  /// até sair da app.
  bool showAllCountries = false;

  void onCountryPrefs() {
    if (mounted) setState(() {});
  }

  String? categoryId;

  /// Barra lateral agrupada por tipo (Desporto, Notícias...) em vez de país.
  bool groupByGenre = false;

  /// TV em direto: 0 todos, 1 favoritos, 2 recentes.
  int liveView = 0;

  /// Ao entrar em TV em direto: favoritos se houver, senão recentes,
  /// senão todos os canais.
  int defaultLiveView() => library.favorites.isNotEmpty
      ? 1
      : library.recents.isNotEmpty
      ? 2
      : 0;

  /// Muda quando é preciso repor o menu de categorias (PIN recusado).
  int dropdownEpoch = 0;
  ChannelLibrary get library => widget.library ?? channelLibrary;

  /// Canal em direto como entrada de lista (`null` se o ID for inválido).
  PlaylistEntry? entryOf(XtreamItem item) {
    final active = client;
    if (active == null || item.kind != XtreamKind.live) return null;
    try {
      return PlaylistEntry(
        title: item.name,
        url: active.stream(item),
        epgId: item.id,
        logo: item.cover,
      );
    } on XtreamException {
      return null;
    }
  }

  EpgRowScheduler? _epgRows;
  XtreamClient? _epgClient;

  /// "Agora / a seguir" das linhas visíveis, um agendador por servidor.
  EpgRowScheduler? get epgRows {
    final active = client;
    if (active == null) return null;
    if (!identical(active, _epgClient)) {
      _epgRows?.dispose();
      _epgClient = active;
      _epgRows = EpgRowScheduler(
        (entry) => entry.epgId == null
            ? Future.value(const <EpgProgram>[])
            : active.shortEpg(entry.epgId!, limit: 2),
      );
    }
    return _epgRows;
  }

  /// Linha compacta de telemóvel: logótipo num cartão, nome com selo de
  /// qualidade e o que está a dar agora.
  Widget phoneTile({
    required XtreamItem item,
    required int index,
    required PlaylistEntry? liveEntry,
    required Map<String, VideoTier> best,
    required VoidCallback onTap,
  }) {
    final live = item.kind == XtreamKind.live;
    final rows = epgRows;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: const Color(0xff121a2e),
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          autofocus: index == 0,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
            child: Row(
              children: [
                Container(
                  width: 64,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xff1c2540),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: live
                      ? ChannelLogo(url: item.cover, size: 38)
                      : Icon(
                          item.kind == XtreamKind.movie
                              ? Icons.movie_outlined
                              : Icons.video_library_outlined,
                          color: Brand.primary,
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DefaultTextStyle.merge(
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        child: live
                            ? ChannelTitle(name: item.name, best: best)
                            : Text(item.name),
                      ),
                      if (liveEntry != null && rows != null)
                        DefaultTextStyle.merge(
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xff9aa5bd),
                          ),
                          child: NowNextLine(
                            channel: liveEntry,
                            scheduler: rows,
                          ),
                        ),
                    ],
                  ),
                ),
                if (liveEntry != null)
                  ExcludeFocus(child: favoriteButton(liveEntry))
                else
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: Icon(Icons.chevron_right, color: Color(0xff6b7591)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget favoriteButton(PlaylistEntry entry) {
    final favorite = library.isFavorite(entry);
    return IconButton(
      tooltip: favorite ? 'Remover dos favoritos' : 'Adicionar aos favoritos',
      icon: Icon(
        favorite ? Icons.star : Icons.star_border,
        color: favorite ? Brand.accentSoft : null,
      ),
      onPressed: () async {
        await library.toggleFavorite(entry);
        if (mounted) setState(() {});
      },
    );
  }

  Future<void> loadLibrary() async {
    await library.load();
    await myList.load();
    if (!mounted) return;
    setState(() {
      // A biblioteca chegou depois de abrir TV em direto: aplica já a vista.
      if (tab == 0 && liveView == 0 && categoryId == null && country == null) {
        liveView = defaultLiveView();
      }
    });
  }

  XtreamClient makeClient(String url, String user, String pass) =>
      widget.clientFactory?.call(url, user, pass) ??
      XtreamClient(server: url, username: user, password: pass);

  @override
  void initState() {
    super.initState();
    restoreSources();
    loadLibrary();
    loadProgress();
    parental.load().then((_) => mounted ? setState(() {}) : null);
    catalogViewPrefs.load().then((_) => mounted ? setState(() {}) : null);
    featuredPrefs.addListener(onCountryPrefs);
    unawaited(featuredPrefs.load());
  }

  Future<void> restoreSources() async {
    try {
      final saved = await store.read();
      if (mounted) {
        setState(() {
          sources = saved;
          showLogin = saved.isEmpty;
          readingSources = false;
        });
        if (pendingSection != null && saved.length == 1) {
          activateSource(saved.first);
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          storageUnavailable = true;
          showLogin = true;
          readingSources = false;
          error = tr('Não foi possível aceder ao armazenamento seguro.');
        });
      }
    }
  }

  /// Ligação da fonte ativa: null = a verificar, true = ligada.
  bool? connected;
  String? connectionError;
  Duration? connectionTime;

  /// Fonte em edição no formulário (guardar substitui-a).
  SavedSource? editingSource;

  Future<void> checkConnection(XtreamClient active) async {
    setState(() {
      connected = null;
      connectionError = null;
    });
    final watch = Stopwatch()..start();
    try {
      await active.authenticate();
      if (!mounted || client != active) return;
      setState(() {
        connected = true;
        connectionTime = watch.elapsed;
      });
    } on XtreamException catch (e) {
      if (!mounted || client != active) return;
      setState(() {
        connected = false;
        connectionError = e.message;
      });
    }
  }

  Widget sourceStatus() {
    final active = client!;
    final account = active.account;
    final now = DateTime.now();
    final (icon, color, state) = switch (connected) {
      null => (Icons.sync, Brand.muted, 'A verificar a ligação…'),
      true => (Icons.check_circle, const Color(0xff4caf50), 'Ligada'),
      false => (Icons.cloud_off, const Color(0xffff7043), tr('Sem ligação')),
    };
    final details = [
      state,
      if (connected == true && connectionTime != null)
        tr('resposta em {0}', [formatDuration(connectionTime!)]),
      if (connected == true && account != null) ...account.describe(now),
    ];
    return Card(
      key: const ValueKey('fonte-ativa'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Fonte ativa: {0}   {1}', [
                      catalogName,
                      active.base.host,
                    ]),
                    maxLines: phone ? 2 : null,
                    overflow: phone ? TextOverflow.ellipsis : null,
                    style: TextStyle(
                      fontSize: phone ? 15 : 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(details.join('   '), style: TextStyle(color: color)),
                  if (connectionError != null) ...[
                    const SizedBox(height: 4),
                    Text(connectionError!),
                  ],
                  if (connected == true && account?.expiresSoon(now) == true)
                    Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        tr(
                          'A conta termina em breve: fale com o fornecedor para renovar.',
                        ),
                        style: TextStyle(color: tvAccent),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (phone)
              IconButton(
                key: const ValueKey('verificar-ligacao'),
                tooltip: tr('Verificar ligação'),
                onPressed: connected == null
                    ? null
                    : () => unawaited(checkConnection(active)),
                icon: const Icon(Icons.network_check),
              )
            else
              TextButton.icon(
                key: const ValueKey('verificar-ligacao'),
                onPressed: connected == null
                    ? null
                    : () => unawaited(checkConnection(active)),
                icon: const Icon(Icons.network_check),
                label: Text(tr('Verificar ligação')),
              ),
          ],
        ),
      ),
    );
  }

  /// Abre o formulário com a fonte; a palavra-passe nunca é mostrada.
  void editSource(SavedSource source) {
    sourceName.text = source.name;
    server.text = source.server;
    username.text = source.username;
    password.clear();
    setState(() {
      editingSource = source;
      showLogin = true;
      error = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr('Altere o que precisar e escreva a palavra-passe para guardar.'),
        ),
      ),
    );
  }

  Future<void> removeSource(SavedSource source) async {
    final name = source.name.isEmpty ? 'Fonte Xtream' : source.name;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Remover "{0}"?', [name])),
        content: Text(
          tr(
            'Apaga deste dispositivo a conta guardada e a cópia local do catálogo e do guia. Os favoritos e o histórico ficam.',
          ),
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('Cancelar')),
          ),
          FilledButton(
            key: const ValueKey('confirmar-remover'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr('Remover')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final updated = [
      for (final s in sources)
        if (!identical(s, source)) s,
    ];
    try {
      await store.save(updated);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Não foi possível alterar o armazenamento seguro. Tente de novo.',
              ),
            ),
          ),
        );
      }
      return;
    }
    final key = XtreamClient.savedAccountKey(source.server, source.username);
    if (key != null) {
      await (catalogCache ?? defaultCatalogCache)?.clearAccount(key);
      await GuideRepository.forget(key, dir: guideDir);
    }
    if (!mounted) return;
    setState(() {
      sources = updated;
      showLogin = updated.isEmpty;
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(tr('"{0}" foi removida.', [name]))));
  }

  /// Para testes: onde ficam as cópias locais.
  CatalogDiskCache? get catalogCache => widget.catalogCache;
  Directory? get guideDir => widget.guideDir;

  void activateSource(SavedSource source, {XtreamClient? validated}) {
    client?.close();
    setState(() {
      connected = validated != null ? true : null;
      connectionError = null;
      connectionTime = null;
      client =
          validated ??
          makeClient(source.server, source.username, source.password);
      catalogName = source.name.isEmpty ? 'Catálogo Xtream' : source.name;
      tab = null;
      query = '';
      country = null;
      categoryId = null;
      catalog = [null, null, null];
      categories = [[], [], []];
      for (var i = 0; i < 3; i++) {
        sectionLoading[i] = false;
        sectionErrors[i] = null;
        categoriesLoaded[i] = false;
        requestVersion[i]++;
      }
    });
    watchRefresh(client!);
    if (validated == null) unawaited(checkConnection(client!));
    final section = pendingSection;
    pendingSection = null;
    if (section == searchSection) {
      // Atalho "Pesquisa" do menu principal.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) openSearch();
      });
    } else if (section != null && section >= 0 && section < 3) {
      unawaited(openSection(section));
    }
  }

  StreamSubscription<String>? _refreshSub;
  bool refreshing = false;

  Widget refreshButton(int index, {bool compact = false}) {
    final at = client?.updatedAt(XtreamKind.values[index]);
    if (compact) {
      return IconButton(
        key: const ValueKey('atualizar-agora'),
        tooltip: at == null
            ? 'Atualizar agora'
            : '${catalogUpdatedLabel(at)}   Atualizar agora',
        onPressed: refreshing ? null : () => refreshNow(index),
        icon: const Icon(Icons.refresh),
      );
    }
    return TextButton.icon(
      key: const ValueKey('atualizar-agora'),
      onPressed: refreshing ? null : () => refreshNow(index),
      icon: refreshing
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.refresh),
      label: Text(
        refreshing
            ? 'A atualizar...'
            : at == null
            ? 'Atualizar agora'
            : catalogUpdatedLabel(at),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Future<void> refreshNow(int index) async {
    final active = client;
    if (active == null) return;
    setState(() => refreshing = true);
    try {
      await active.refreshNow(
        XtreamKind.values[index],
        categoryId: index == tab ? categoryId : null,
      );
    } on XtreamException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => refreshing = false);
    }
  }

  /// A cópia local de um catálogo foi atualizada em segundo plano: mostra
  /// os dados novos sem apagar o ecrã.
  void watchRefresh(XtreamClient active) {
    unawaited(_refreshSub?.cancel());
    _refreshSub = active.refreshed.listen((action) {
      if (!mounted || client != active) return;
      const lists = ['get_live_streams', 'get_vod_streams', 'get_series'];
      const groups = [
        'get_live_categories',
        'get_vod_categories',
        'get_series_categories',
      ];
      final list = lists.indexOf(action);
      final group = groups.indexOf(action);
      if (list >= 0) {
        _fullCatalog.remove(XtreamKind.values[list]);
        if (list == 1 || list == 2) {
          _browse = null;
          browseEpoch++;
        }
        if (tab == list && catalog[list] != null) {
          unawaited(loadItems(list, categoryId, quiet: true));
        } else if (tab == list) {
          setState(() {});
        }
      } else if (group >= 0 && categoriesLoaded[group]) {
        unawaited(
          active.categories(XtreamKind.values[group]).then((value) {
            if (mounted && client == active) {
              setState(() => categories[group] = value);
            }
          }, onError: (_) {}),
        );
      }
    });
  }

  Future<void> openSection(int index) async {
    if (tab == index) return;
    setState(() {
      if (tab != index && index != 0) {
        catalog[index] = null;
        requestVersion[index]++;
        sectionLoading[index] = false;
      }
      tab = index;
      country = null;
      categoryId = null;
      query = '';
      if (index == 0) liveView = defaultLiveView();
    });
    if (categoriesLoaded[index]) {
      if (index == 0 && catalog[index] == null && !sectionLoading[index]) {
        await loadItems(index, null);
      }
      return;
    }
    final active = client!;
    setState(() {
      sectionLoading[index] = true;
      sectionErrors[index] = null;
    });
    try {
      List<XtreamCategory> groups;
      try {
        groups = await active.categories(XtreamKind.values[index]);
      } on XtreamException {
        groups = [];
      }
      if (!mounted || client != active) return;
      setState(() {
        categories[index] = groups;
        categoriesLoaded[index] = true;
        sectionLoading[index] = false;
      });
      if (index == 0 || groups.isEmpty) await loadItems(index, null);
    } on XtreamException catch (e) {
      if (mounted && client == active) {
        setState(() {
          sectionLoading[index] = false;
          sectionErrors[index] = e.message;
        });
      }
    }
  }

  Future<void> loadItems(
    int index,
    String? selectedCategory, {
    bool quiet = false,
  }) async {
    final active = client!;
    final version = ++requestVersion[index];
    if (!quiet) {
      setState(() {
        sectionLoading[index] = true;
        sectionErrors[index] = null;
        catalog[index] = null;
      });
    }
    try {
      final items = await active.load(
        XtreamKind.values[index],
        categoryId: selectedCategory,
      );
      if (!mounted || client != active || requestVersion[index] != version) {
        return;
      }
      setState(() {
        catalog[index] = items;
        sectionLoading[index] = false;
      });
    } on XtreamException catch (e) {
      if (mounted && client == active && requestVersion[index] == version) {
        setState(() {
          sectionLoading[index] = false;
          sectionErrors[index] = e.message;
        });
      }
    }
  }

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
      pending = makeClient(server.text, username.text.trim(), password.text);
      await pending.authenticate();
      if (storageUnavailable) throw StateError('storage unavailable');
      final source = SavedSource(
        name: sourceName.text.trim(),
        server: pending.base.toString(),
        username: username.text.trim(),
        password: password.text,
      );
      final updated = [
        ...sources.where(
          (s) =>
              (s.server != source.server || s.username != source.username) &&
              !identical(s, editingSource),
        ),
        source,
      ];
      await store.save(updated);
      if (!mounted) {
        pending.close();
        return;
      }
      setState(() {
        sources = updated;
        loading = false;
        editingSource = null;
      });
      activateSource(source, validated: pending);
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
          error = tr(
            'Não foi possível guardar a fonte no armazenamento seguro.',
          );
          loading = false;
        });
      }
    }
  }

  /// Ao voltar do ecrã inteiro, reabre a pré-visualização do mesmo vídeo.
  void Function(Uri)? returnListener;

  @override
  void dispose() {
    featuredPrefs.removeListener(onCountryPrefs);
    if (previewReturn.onOffered == returnListener) {
      previewReturn.onOffered = null;
    }
    _epgRows?.dispose();
    unawaited(_refreshSub?.cancel());
    client?.close();
    sourceName.dispose();
    server.dispose();
    username.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: client == null ? const {} : searchShortcuts(openSearch),
    child: scaffold(),
  );

  /// Telemóvel na vertical: navegação em baixo e filtros numa folha.
  bool get phone => MediaQuery.sizeOf(context).width < 600;

  Widget scaffold() {
    final mobileNav = phone && client != null && tab != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(client == null ? 'Fontes Xtream' : catalogName),
        actions: [
          if (client != null)
            IconButton(
              tooltip: tr('Pesquisar canais, filmes e séries (Ctrl+F)'),
              icon: const Icon(Icons.search),
              onPressed: openSearch,
            ),
          if (mobileNav) refreshButton(tab!, compact: true),
          if (mobileNav)
            PopupMenuButton<String>(
              key: const ValueKey('menu-telemovel'),
              tooltip: tr('Mais opções'),
              onSelected: (value) {
                if (value == 'conteudo') setState(() => tab = null);
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'conteudo',
                  child: ListTile(
                    leading: Icon(Icons.dashboard_outlined),
                    title: Text(tr('Escolher conteúdo')),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
        ],
      ),
      bottomNavigationBar: mobileNav
          ? NavigationBar(
              key: const ValueKey('nav-telemovel'),
              height: 64,
              selectedIndex: tab!,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              onDestinationSelected: (i) => unawaited(openSection(i)),
              destinations: [
                NavigationDestination(
                  icon: Icon(Icons.live_tv_outlined),
                  selectedIcon: Icon(Icons.live_tv),
                  label: tr('TV'),
                ),
                NavigationDestination(
                  icon: Icon(Icons.movie_outlined),
                  selectedIcon: Icon(Icons.movie),
                  label: tr('Filmes'),
                ),
                NavigationDestination(
                  icon: Icon(Icons.video_library_outlined),
                  selectedIcon: Icon(Icons.video_library),
                  label: tr('Séries'),
                ),
              ],
            )
          : null,
      body: readingSources
          ? const Center(child: CircularProgressIndicator())
          : client != null
          ? (tab == null ? sectionsView() : catalogView())
          : showLogin
          ? loginView()
          : sourcesView(),
    );
  }

  /// TV: os dados escrevem-se no telemóvel (QR) e chegam pela rede local.
  Future<void> loginWithPhone() async {
    final data = await showPhoneLogin(
      context,
      defaultServer: server.text.trim(),
    );
    if (data == null || !mounted) return;
    setState(() {
      server.text = data.server;
      username.text = data.username;
      password.text = data.password;
      if (data.name.isNotEmpty) sourceName.text = data.name;
    });
    await login();
  }

  Widget loginView() => Center(
    child: SingleChildScrollView(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('Ligue o seu provedor'),
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Text(
                tr(
                  'A fonte será validada e guardada de forma segura neste dispositivo.',
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: sourceName,
                enabled: !loading,
                maxLength: 80,
                decoration: InputDecoration(
                  labelText: tr('Nome da fonte (opcional)'),
                  hintText: tr('Ex.: Sala ou Provedor principal'),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: server,
                enabled: !loading,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: tr('Servidor'),
                  hintText: tr('https://servidor:porta'),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: username,
                enabled: !loading,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: tr('Utilizador'),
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
                decoration: InputDecoration(
                  labelText: tr('Palavra-passe'),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                tr(
                  'Use HTTPS quando disponível. Em HTTP, os dados podem ser lidos na rede.',
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, style: const TextStyle(color: Colors.redAccent)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: loading ? null : login,
                child: Text(loading ? tr('A ligar…') : tr('Ligar')),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const ValueKey('entrar-com-telemovel'),
                onPressed: loading ? null : loginWithPhone,
                icon: const Icon(Icons.qr_code_2),
                label: Text(tr('Entrar com o telemóvel')),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget sourcesView() => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Text(
        tr('As suas fontes'),
        style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 16),
      for (final (index, source) in sources.indexed)
        ListTile(
          autofocus: index == 0,
          leading: const Icon(Icons.live_tv),
          title: Text(source.name.isEmpty ? 'Fonte Xtream' : source.name),
          subtitle: Text(Uri.tryParse(source.server)?.host ?? ''),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: ValueKey('editar-fonte-$index'),
                tooltip: tr('Editar nome, servidor ou palavra-passe'),
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => editSource(source),
              ),
              IconButton(
                key: ValueKey('remover-fonte-$index'),
                tooltip: tr('Remover deste dispositivo'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () => unawaited(removeSource(source)),
              ),
            ],
          ),
          onTap: () => activateSource(source),
        ),
      const SizedBox(height: 16),
      OutlinedButton.icon(
        onPressed: () => setState(() {
          showLogin = true;
          error = null;
        }),
        icon: const Icon(Icons.add),
        label: Text(tr('Adicionar fonte Xtream')),
      ),
    ],
  );

  Widget sectionsView() => ListView(
    padding: EdgeInsets.all(phone ? 16 : 24),
    children: [
      Text(
        catalogName,
        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 12),
      sourceStatus(),
      const SizedBox(height: 16),
      Text(tr('Escolha o conteúdo que pretende carregar.')),
      const SizedBox(height: 20),
      Wrap(
        children: [
          for (final (i, (icon, label, hint)) in [
            (Icons.live_tv, tr('TV em direto'), 'Canais e guia'),
            (Icons.movie_outlined, 'Filmes', tr('Capas por categoria')),
            (Icons.video_library_outlined, 'Séries', 'Temporadas e episódios'),
          ].indexed)
            HomeTile(
              autofocus: i == 0,
              width: phone ? MediaQuery.sizeOf(context).width - 40 : 240,
              height: phone ? 104 : 130,
              icon: icon,
              title: label,
              subtitle: hint,
              onPressed: () => openSection(i),
            ),
        ],
      ),
      ...continueWatchingTiles(),
      const SizedBox(height: 20),
      TextButton(
        onPressed: () {
          client?.close();
          setState(() {
            client = null;
            showLogin = false;
          });
        },
        child: Text(tr('Mudar de fonte')),
      ),
    ],
  );

  Widget catalogView() {
    final currentTab = tab!;
    final items = catalog[currentTab] ?? [];
    // Perfil Crianças: só categorias infantis.
    final groups = kidsProfileActive
        ? [
            for (final g in categories[currentTab])
              if (looksForKids(g.name)) g,
          ]
        : categories[currentTab];
    final byId = {for (final group in groups) group.id: group};
    final countrySet = groups
        .map((group) => countryForCategory(group.name))
        .toSet();
    if (items.any((item) => !byId.containsKey(item.categoryId))) {
      countrySet.add('Outros');
    }
    final countries = countrySet.toList()..sort(compareCountries);
    String groupKey(String id) => '${client!.accountKey}|$currentTab|$id';
    // Filmes sem categoria nem pesquisa: destaque e filas (estilo streaming).
    final browsing =
        (currentTab == 1 || currentTab == 2) &&
        categoryId == null &&
        query.isEmpty &&
        country == null &&
        yearFilter == null &&
        widget.movieBrowse;
    // Países/línguas de Definições (Filmes e Séries), se houver categorias.
    final myCountries =
        currentTab != 0 &&
        !showAllCountries &&
        featuredPrefs.filtersContent &&
        groups.any((g) => featuredPrefs.allowsCategory(g.name));
    final filteredGroups = arrangeGroups(
      groups
          .where(
            (group) =>
                (country == null ||
                    countryForCategory(group.name) == country) &&
                (!myCountries || featuredPrefs.allowsCategory(group.name)),
          )
          .toList(),
      groupKey,
      library,
    );
    var visible = items
        .where(
          (item) =>
              item.name.toLowerCase().contains(query) &&
              (categoryId == null || item.categoryId == categoryId) &&
              (!kidsProfileActive || byId.containsKey(item.categoryId)) &&
              // Grupos ocultos não aparecem em "Todas as categorias".
              (categoryId != null ||
                  !library.isGroupHidden(groupKey(item.categoryId))) &&
              // Controlo parental: grupos bloqueados só com o PIN.
              !parental.hides(
                groupKey(item.categoryId),
                byId[item.categoryId]?.name ?? '',
              ) &&
              (country == null ||
                  countryForCategory(byId[item.categoryId]?.name ?? '') ==
                      country) &&
              (currentTab == 0 ||
                  yearFilter == null ||
                  yearFilter!.matches(item.year)) &&
              (!myCountries ||
                  categoryId != null ||
                  featuredPrefs.allowsCategory(
                    byId[item.categoryId]?.name ?? '',
                  )),
        )
        .toList(growable: false);
    // TV em direto: vista de favoritos ou recentes, na ordem do cliente.
    if (currentTab == 0 && liveView != 0) {
      int rank(XtreamItem item) {
        final entry = entryOf(item);
        if (entry == null) return -1;
        return liveView == 1
            ? library.favoriteRank(entry)
            : library.recentRank(entry);
      }

      visible = visible.where((item) => rank(item) >= 0).toList()
        ..sort((a, b) => rank(a).compareTo(rank(b)));
    }
    Future<void> chooseCategory(String? value) async {
      final name = byId[value]?.name ?? '';
      if (value != null && parental.hides(groupKey(value), name)) {
        final pin = await askPin(
          context,
          message: tr('Este grupo está bloqueado.'),
        );
        if (!mounted) return;
        if (pin == null || !parental.unlock(pin)) {
          if (pin != null) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(tr('PIN errado.'))));
          }
          // Repõe a escolha anterior no menu.
          setState(() => dropdownEpoch++);
          return;
        }
      }
      setState(() => categoryId = value);
      if (currentTab != 0) loadItems(currentTab, value);
    }

    // Barra lateral (ecrãs largos: TV e PC): listas e categorias sempre à
    // vista, como nas apps de IPTV de referência.
    Widget sideItem({
      required String label,
      required bool selected,
      required VoidCallback onTap,
      IconData? icon,
    }) =>
        SideNavItem(label: label, selected: selected, icon: icon, onTap: onTap);

    Future<void> organizeGroups() async {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => OrganizeGroupsScreen(
            groups: groups,
            keyOf: groupKey,
            library: library,
            parental: parental,
          ),
        ),
      );
      if (!mounted) return;
      setState(() {
        // A categoria escolhida pode ter ficado oculta.
        if (categoryId != null &&
            library.isGroupHidden(groupKey(categoryId!))) {
          categoryId = null;
        }
      });
    }

    // Atalho para ver o catálogo de todos os países (ou voltar aos meus).
    Widget countriesChip() => FilterChip(
      key: const ValueKey('meus-paises'),
      avatar: const Icon(Icons.language, size: 18),
      label: Text(
        showAllCountries
            ? tr('Todos os países')
            : featuredCountriesLabel(featuredPrefs.countries),
      ),
      selected: !showAllCountries,
      onSelected: (v) => setState(() {
        showAllCountries = !v;
        categoryId = null;
        dropdownEpoch++;
      }),
    );

    Widget yearButton() => YearFilterButton(
      value: yearFilter,
      onChanged: (range) {
        setState(() => yearFilter = range);
        // Ano sem categoria: precisa do catálogo todo deste separador.
        if (range != null &&
            categoryId == null &&
            catalog[currentTab] == null &&
            !sectionLoading[currentTab]) {
          unawaited(loadItems(currentTab, null));
        }
      },
    );

    Widget viewToggle() => SegmentedButton<bool>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(
          value: true,
          icon: Icon(Icons.grid_view),
          label: Text(tr('Mosaico')),
        ),
        ButtonSegment(
          value: false,
          icon: Icon(Icons.view_list),
          label: Text(tr('Lista')),
        ),
      ],
      selected: {catalogViewPrefs.mosaic},
      onSelectionChanged: (value) async {
        await catalogViewPrefs.setMosaic(value.first);
        if (mounted) setState(() {});
      },
    );

    Widget searchField({bool dense = false, bool pill = false}) => TextField(
      key: ValueKey('search-$currentTab'),
      onChanged: (value) => setState(() => query = value.trim().toLowerCase()),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        isDense: dense || pill,
        prefixIcon: const Icon(Icons.search),
        hintText: currentTab == 0
            ? 'Pesquisar canais'
            : currentTab == 1
            ? 'Pesquisar filmes'
            : tr('Pesquisar séries'),
        filled: pill,
        fillColor: pill ? const Color(0xff1a2136) : null,
        contentPadding: pill ? const EdgeInsets.symmetric(vertical: 12) : null,
        border: pill
            ? OutlineInputBorder(
                borderRadius: BorderRadius.circular(28),
                borderSide: BorderSide.none,
              )
            : const OutlineInputBorder(),
      ),
    );

    String groupLabel(XtreamCategory group) =>
        parental.isLocked(groupKey(group.id), group.name)
        ? '${group.name} (${tr('com PIN')})'
        : group.name;

    Widget groupItem(XtreamCategory group, {bool clean = false}) => sideItem(
      label: clean
          ? groupLabel(XtreamCategory(group.id, cleanCategoryName(group.name)))
          : groupLabel(group),
      selected: categoryId == group.id,
      onTap: () {
        if (currentTab == 0) setState(() => liveView = 0);
        unawaited(chooseCategory(group.id));
      },
    );

    // Categorias agrupadas por país (por região) ou por tipo; cada grupo
    // abre e fecha.
    final byCountry = <String, List<XtreamCategory>>{};
    final byGenre = <CategoryGenre, List<XtreamCategory>>{};
    for (final group in filteredGroups) {
      byCountry
          .putIfAbsent(countryForCategory(group.name), () => [])
          .add(group);
      byGenre.putIfAbsent(categoryGenre(group.name), () => []).add(group);
    }
    final countryNames = byCountry.keys.toList()..sort(compareCountries);
    final genres = byGenre.keys.toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    final canGroupByGenre = byGenre.length > 1 && filteredGroups.length > 6;
    final showGenres = groupByGenre && canGroupByGenre;

    Widget groupHeader({
      required String key,
      required Widget leading,
      required String title,
      required List<XtreamCategory> items,
      required bool clean,
    }) => ExpansionTile(
      key: PageStorageKey('grupo-$currentTab-$key'),
      dense: true,
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: 8),
      childrenPadding: const EdgeInsets.only(left: 12),
      leading: leading,
      initiallyExpanded: items.any((g) => g.id == categoryId),
      title: Text(
        '$title (${items.length})',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: items.any((g) => g.id == categoryId)
              ? FontWeight.w800
              : FontWeight.w500,
        ),
      ),
      children: [for (final group in items) groupItem(group, clean: clean)],
    );

    List<Widget> countryTree() {
      final out = <Widget>[];
      String? region;
      for (final name in countryNames) {
        final info = countryNamed(name);
        if (countryNames.length > 8 && info.region != region) {
          region = info.region;
          out.add(RegionCaption(region));
        }
        out.add(
          groupHeader(
            key: 'pais-$name',
            leading: CountryBadge(code: info.code),
            title: name,
            items: byCountry[name]!,
            clean: true,
          ),
        );
      }
      return out;
    }

    List<Widget> genreTree() => [
      for (final genre in genres)
        groupHeader(
          key: 'tipo-${genre.name}',
          leading: Icon(genreIcon(genre), size: 20),
          title: tr(genre.label),
          items: byGenre[genre]!,
          clean: false,
        ),
    ];
    Widget sidebar() => FocusTraversalGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          searchField(dense: true),
          const SizedBox(height: 10),
          Expanded(
            child: ListView(
              children: [
                if (currentTab == 0)
                  for (final (value, label, icon) in [
                    (0, tr('Todos os canais'), Icons.live_tv),
                    (1, 'Favoritos', Icons.star),
                    (2, 'Recentes', Icons.history),
                  ])
                    sideItem(
                      label: label,
                      icon: icon,
                      selected:
                          liveView == value &&
                          (value != 0 || categoryId == null),
                      onTap: () {
                        setState(() => liveView = value);
                        if (value == 0) unawaited(chooseCategory(null));
                      },
                    ),
                if (currentTab == 0) const Divider(),
                if (currentTab != 0)
                  sideItem(
                    label: tr('Todas as categorias'),
                    icon: Icons.apps,
                    selected: categoryId == null,
                    onTap: () => unawaited(chooseCategory(null)),
                  ),
                if (canGroupByGenre)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: false,
                          icon: Icon(Icons.public, size: 18),
                          label: Text(tr('Países')),
                        ),
                        ButtonSegment(
                          value: true,
                          icon: Icon(Icons.category_outlined, size: 18),
                          label: Text(tr('Tipos')),
                        ),
                      ],
                      selected: {showGenres},
                      onSelectionChanged: (v) =>
                          setState(() => groupByGenre = v.first),
                    ),
                  ),
                if (showGenres)
                  ...genreTree()
                else if (countryNames.length <= 1)
                  for (final group in filteredGroups) groupItem(group)
                else
                  ...countryTree(),
              ],
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: organizeGroups,
            icon: const Icon(Icons.tune),
            label: Text(tr('Organizar grupos')),
          ),
        ],
      ),
    );

    // Telemóvel: categorias numa folha que sobe de baixo, com os países
    // em cima (como nas apps de streaming), em vez de dois menus.
    Future<void> showCategorySheet() async {
      final picked = await showModalBottomSheet<(String?, String?, bool)>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: const Color(0xff111729),
        builder: (sheetContext) {
          var sheetCountry = country;
          return StatefulBuilder(
            builder: (context, setSheet) {
              final shown = arrangeGroups(
                groups
                    .where(
                      (g) =>
                          (sheetCountry == null ||
                              countryForCategory(g.name) == sheetCountry) &&
                          (!myCountries ||
                              featuredPrefs.allowsCategory(g.name)),
                    )
                    .toList(),
                groupKey,
                library,
              );
              return DraggableScrollableSheet(
                expand: false,
                initialChildSize: 0.8,
                minChildSize: 0.4,
                maxChildSize: 0.95,
                builder: (context, scroll) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              tr('Categorias'),
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => Navigator.pop(sheetContext, (
                              country,
                              categoryId,
                              true,
                            )),
                            icon: const Icon(Icons.tune, size: 18),
                            label: Text(tr('Organizar grupos')),
                          ),
                        ],
                      ),
                    ),
                    if (countries.length > 1)
                      SizedBox(
                        height: 44,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: [
                            for (final value in [null, ...countries])
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  showCheckmark: false,
                                  avatar: value == null
                                      ? const Icon(Icons.public, size: 18)
                                      : null,
                                  label: Text(value ?? tr('Todos os países')),
                                  selected: sheetCountry == value,
                                  onSelected: (_) =>
                                      setSheet(() => sheetCountry = value),
                                ),
                              ),
                          ],
                        ),
                      ),
                    const Divider(height: 16),
                    Expanded(
                      child: ListView(
                        controller: scroll,
                        padding: const EdgeInsets.only(bottom: 24),
                        children: [
                          ListTile(
                            leading: const Icon(Icons.apps),
                            title: Text(
                              sheetCountry == null
                                  ? tr('Todas as categorias')
                                  : tr('Tudo de {0}', [sheetCountry]),
                            ),
                            trailing: Text('${shown.length}'),
                            selected:
                                categoryId == null && sheetCountry == country,
                            onTap: () => Navigator.pop(sheetContext, (
                              sheetCountry,
                              null,
                              false,
                            )),
                          ),
                          for (final g in shown)
                            ListTile(
                              key: ValueKey('folha-cat-${g.id}'),
                              dense: true,
                              leading: CountryBadge(
                                code: countryNamed(
                                  countryForCategory(g.name),
                                ).code,
                              ),
                              title: Text(
                                groupLabel(
                                  XtreamCategory(
                                    g.id,
                                    cleanCategoryName(g.name),
                                  ),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              selected: categoryId == g.id,
                              onTap: () => Navigator.pop(sheetContext, (
                                sheetCountry,
                                g.id,
                                false,
                              )),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      );
      if (picked == null || !mounted) return;
      final (newCountry, newCategory, organize) = picked;
      if (organize) {
        await organizeGroups();
        return;
      }
      if (newCountry != country) {
        setState(() {
          country = newCountry;
          categoryId = null;
          if (currentTab != 0) {
            catalog[currentTab] = null;
            requestVersion[currentTab]++;
            sectionLoading[currentTab] = false;
          }
        });
      }
      if (currentTab == 0) setState(() => liveView = 0);
      // Só país escolhido em filmes/séries: carrega por categoria depois.
      if (newCategory == null && newCountry != null && currentTab != 0) return;
      await chooseCategory(newCategory);
    }

    List<Widget> phoneHeader() {
      final group = byId[categoryId];
      final filterLabel = group != null
          ? cleanCategoryName(group.name)
          : country ?? 'Categorias';
      final filtered = group != null || country != null;
      Widget gap(Widget child) =>
          Padding(padding: const EdgeInsets.only(right: 8), child: child);
      return [
        searchField(pill: true),
        const SizedBox(height: 10),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              if (groups.isNotEmpty)
                gap(
                  InputChip(
                    key: const ValueKey('chip-categorias'),
                    avatar: Icon(
                      filtered ? Icons.filter_alt : Icons.category_outlined,
                      size: 18,
                    ),
                    label: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 160),
                      child: Text(
                        filterLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    selected: filtered,
                    showCheckmark: false,
                    onPressed: showCategorySheet,
                    onDeleted: filtered
                        ? () {
                            setState(() {
                              if (country != null && currentTab != 0) {
                                catalog[currentTab] = null;
                                requestVersion[currentTab]++;
                                sectionLoading[currentTab] = false;
                              }
                              country = null;
                              categoryId = null;
                            });
                          }
                        : null,
                    deleteIcon: const Icon(Icons.close, size: 16),
                  ),
                ),
              if (currentTab == 0)
                for (final (value, label, icon) in const [
                  (0, 'Todos', Icons.live_tv),
                  (1, 'Favoritos', Icons.star_rounded),
                  (2, 'Recentes', Icons.history),
                ])
                  gap(
                    ChoiceChip(
                      showCheckmark: false,
                      avatar: Icon(icon, size: 18),
                      label: Text(tr(label)),
                      selected: liveView == value,
                      onSelected: (_) => setState(() => liveView = value),
                    ),
                  ),
              if (currentTab == 0 && visible.isNotEmpty)
                gap(
                  ActionChip(
                    avatar: const Icon(Icons.calendar_view_week, size: 18),
                    label: Text(tr('Guia de TV')),
                    onPressed: () => openGuide(visible),
                  ),
                ),
              if (currentTab != 0 && featuredPrefs.filtersContent)
                gap(countriesChip()),
              if (currentTab != 0) gap(yearButton()),
              if (currentTab != 0)
                IconButton(
                  key: const ValueKey('vista-telemovel'),
                  tooltip: catalogViewPrefs.mosaic
                      ? tr('Ver em lista')
                      : tr('Ver em mosaico'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    await catalogViewPrefs.setMosaic(!catalogViewPrefs.mosaic);
                    if (mounted) setState(() {});
                  },
                  icon: Icon(
                    catalogViewPrefs.mosaic ? Icons.view_list : Icons.grid_view,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
      ];
    }

    final wide = MediaQuery.sizeOf(context).width >= 900 && groups.isNotEmpty;
    final selectedGroup = byId[categoryId];
    final kindWord = tr(
      currentTab == 0
          ? 'canais'
          : currentTab == 1
          ? 'filmes'
          : 'séries',
    );
    final kindOne = tr(
      currentTab == 0
          ? 'canal'
          : currentTab == 1
          ? 'filme'
          : 'série',
    );
    // Cabeçalho da área de conteúdo (ecrãs largos).
    Widget contentHeader() => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  currentTab == 0 && liveView == 1
                      ? 'Favoritos'
                      : currentTab == 0 && liveView == 2
                      ? 'Recentes'
                      : selectedGroup?.name ??
                            (currentTab == 0
                                ? tr('Todos os canais')
                                : currentTab == 1
                                ? tr('Todos os filmes')
                                : tr('Todas as séries')),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (catalog[currentTab] != null)
                  Text(
                    query.isEmpty
                        ? '${visible.length} ${visible.length == 1 ? kindOne : kindWord}'
                        : tr('{0} {1} com "{2}"', [
                            visible.length,
                            visible.length == 1 ? kindOne : kindWord,
                            query,
                          ]),
                    style: TextStyle(color: Brand.muted),
                  ),
              ],
            ),
          ),
          if (currentTab == 0 && visible.isNotEmpty)
            FilledButton.tonalIcon(
              onPressed: () => openGuide(visible),
              icon: const Icon(Icons.grid_view),
              label: Text(tr('Guia de TV')),
            ),
          if (currentTab != 0 && featuredPrefs.filtersContent) countriesChip(),
          if (currentTab != 0) yearButton(),
          if (currentTab != 0) viewToggle(),
        ],
      ),
    );

    // Ecrãs largos, TV em direto: lista + pré-visualização do canal.
    Widget withPreview(Widget list) {
      if (!wide || currentTab == 2 || !widget.livePreview || browsing) {
        previewShown = false;
        return list;
      }
      final live = currentTab == 0;
      previewShown = live;
      // Só o que pertence ao separador aberto (canal ou filme).
      final chosen = previewItem;
      final item = chosen != null && (chosen.kind == XtreamKind.live) == live
          ? chosen
          : null;
      // Filmes: sem título escolhido (ou depois de "Fechar"), o mosaico
      // ocupa a largura toda.
      if (!live && item == null) return list;
      final entry = item == null ? null : previewEntryOf(item);
      final width = (MediaQuery.sizeOf(context).width * 0.34).clamp(
        340.0,
        640.0,
      );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: list),
          const SizedBox(width: 20),
          SizedBox(
            width: width,
            child: entry == null
                ? live
                      ? const PreviewPlaceholder()
                      : const PreviewPlaceholder(text: previewMovieHint)
                : ChannelPreview(
                    channel: entry,
                    epg: live ? epgRows : null,
                    live: live,
                    startAt: live ? null : progress.resumeAt(entry),
                    onStopped: savePreviewProgress,
                    subtitle: !live && item!.rating.isNotEmpty
                        ? '${tr('Nota')} ${item.rating}'
                        : null,
                    videoBuilder: widget.previewVideoBuilder,
                    onMaximize: () => maximize(item!, visible),
                    onClose: () => setState(() => previewItem = null),
                    actions: live ? const [] : previewActions(item!),
                  ),
          ),
        ],
      );
    }

    // Selo de qualidade: a versão que vai tocar (melhor do mesmo canal).
    final liveBest = currentTab == 0
        ? bestTiers(visible.map((v) => v.name))
        : const <String, VideoTier>{};
    final main = Column(
      children: [
        if (phone) ...phoneHeader(),
        if (!phone)
          Row(
            children: [
              Flexible(
                child: SegmentedButton<int>(
                  segments: [
                    ButtonSegment(value: 0, label: Text(tr('TV em direto'))),
                    ButtonSegment(value: 1, label: Text(tr('Filmes'))),
                    ButtonSegment(value: 2, label: Text(tr('Séries'))),
                  ],
                  selected: {currentTab},
                  onSelectionChanged: (value) => openSection(value.first),
                ),
              ),
              const SizedBox(width: 12),
              TextButton(
                onPressed: () => setState(() => tab = null),
                child: Text(tr('Escolher conteúdo')),
              ),
              if (wide)
                Flexible(child: refreshButton(currentTab))
              else
                refreshButton(currentTab, compact: true),
            ],
          ),
        if (!phone) const SizedBox(height: 16),
        if (wide) contentHeader(),
        if (groups.isNotEmpty && !wide && !phone) ...[
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<String>(
                  initialValue: country,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: tr('País'),
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem<String>(
                      value: null,
                      child: Text(tr('Todos os países')),
                    ),
                    for (final value in countries)
                      DropdownMenuItem(value: value, child: Text(value)),
                  ],
                  onChanged: (value) => setState(() {
                    country = value;
                    categoryId = null;
                    if (currentTab != 0) {
                      catalog[currentTab] = null;
                      requestVersion[currentTab]++;
                      sectionLoading[currentTab] = false;
                    }
                  }),
                ),
              ),
              SizedBox(
                width: 300,
                child: DropdownButtonFormField<String>(
                  key: ValueKey(
                    '$currentTab/$country/$dropdownEpoch/${filteredGroups.map((g) => g.id).join(',')}',
                  ),
                  initialValue: categoryId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: tr('Categoria'),
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem<String>(
                      value: null,
                      child: Text(tr('Todas as categorias')),
                    ),
                    for (final group in filteredGroups)
                      DropdownMenuItem(
                        value: group.id,
                        child: Text(
                          groupLabel(group),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: chooseCategory,
                ),
              ),
              if (currentTab != 0 && featuredPrefs.filtersContent)
                countriesChip(),
              if (currentTab != 0) yearButton(),
              if (currentTab != 0) viewToggle(),
              OutlinedButton.icon(
                onPressed: organizeGroups,
                icon: const Icon(Icons.tune),
                label: Text(tr('Organizar grupos')),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (!wide && !phone) searchField(),
        if (currentTab == 0 && !wide && !phone) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            children: [
              for (final (value, label) in [
                (0, tr('Todos os canais')),
                (1, 'Favoritos'),
                (2, 'Recentes'),
              ])
                ChoiceChip(
                  label: Text(tr(label)),
                  selected: liveView == value,
                  onSelected: (_) => setState(() => liveView = value),
                ),
              if (visible.isNotEmpty)
                ActionChip(
                  avatar: const Icon(Icons.grid_view, size: 18),
                  label: Text(tr('Guia de TV')),
                  onPressed: () => openGuide(visible),
                ),
            ],
          ),
        ],
        SizedBox(height: phone ? 4 : 12),
        Expanded(
          child: withPreview(
            sectionLoading[currentTab]
                ? CatalogLoading(client: client)
                : sectionErrors[currentTab] != null
                ? CatalogErrorView(
                    message: sectionErrors[currentTab]!,
                    onRetry: () {
                      if (categoriesLoaded[currentTab]) {
                        loadItems(currentTab, categoryId);
                      } else {
                        setState(() => tab = null);
                        openSection(currentTab);
                      }
                    },
                  )
                : browsing
                ? MovieBrowse(
                    loading: CatalogLoading(client: client),
                    key: ValueKey(
                      'browse-${client!.accountKey}-$activeProfileId-$currentTab-$browseEpoch-$myCountries-${featuredPrefs.countries.join()}',
                    ),
                    items: browseItems(client!, XtreamKind.values[currentTab]),
                    emptyText: currentTab == 2
                        ? tr('Sem séries.')
                        : tr('Sem filmes.'),
                    errorText: currentTab == 2
                        ? tr('Não foi possível carregar as séries.')
                        : tr('Não foi possível carregar os filmes.'),
                    playLabel: currentTab == 2 ? 'Episódios' : 'Ver',
                    onRetry: () => setState(() {
                      browseEpoch++;
                      _browse = null;
                      _fullCatalog.remove(XtreamKind.values[currentTab]);
                    }),
                    groups: [
                      for (final g in filteredGroups)
                        if (!library.isGroupHidden(groupKey(g.id)) &&
                            !parental.hides(groupKey(g.id), g.name))
                          g,
                    ],
                    loadInfo: contentLanguage.wrap(client!.vodInfo),
                    progressOf: progressOf,
                    onPlay: (item) => item.kind == XtreamKind.series
                        ? openItem(item, const [])
                        : play(item),
                    onDetails: openDetails,
                    onCategory: chooseCategory,
                    actionsFor: (item) => posterActions(item, const []),
                    onlyGroups: myCountries,
                    inMyList: inMyList,
                  )
                : catalog[currentTab] == null && groups.isNotEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (phone) ...[
                          Icon(
                            Icons.category_outlined,
                            size: 48,
                            color: Brand.primary,
                          ),
                          const SizedBox(height: 12),
                        ],
                        Text(
                          tr(
                            'Escolha uma categoria para carregar os conteúdos.',
                          ),
                          textAlign: TextAlign.center,
                        ),
                        if (phone) ...[
                          const SizedBox(height: 16),
                          FilledButton.tonalIcon(
                            onPressed: showCategorySheet,
                            icon: const Icon(Icons.category_outlined),
                            label: Text(tr('Ver categorias')),
                          ),
                        ],
                      ],
                    ),
                  )
                : visible.isEmpty
                ? Center(
                    child: Text(
                      currentTab == 0 && liveView == 1
                          ? tr(
                              'Ainda não tem favoritos. Use ☆ ao lado de um canal.',
                            )
                          : currentTab == 0 && liveView == 2
                          ? tr('Ainda não viu nenhum canal.')
                          : tr('Não há conteúdos para mostrar.'),
                    ),
                  )
                : currentTab != 0 && catalogViewPrefs.mosaic
                ? PosterGrid(
                    key: ValueKey('mosaic-$currentTab'),
                    count: visible.length,
                    titleOf: (i) => visible[i].name,
                    imageOf: (i) => visible[i].cover,
                    ratingOf: (i) => visible[i].rating,
                    onOpen: (i) => tapItem(visible[i], visible, wide),
                    actionsOf: (i) => posterActions(visible[i], visible),
                    selected: wide && previewItem != null
                        ? visible.indexWhere((v) => v.id == previewItem!.id)
                        : -1,
                  )
                : ListView.builder(
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final item = visible[index];
                      final liveEntry = currentTab == 0 ? entryOf(item) : null;
                      final rows = epgRows;
                      if (phone) {
                        return phoneTile(
                          item: item,
                          index: index,
                          liveEntry: liveEntry,
                          best: liveBest,
                          onTap: () => tapItem(item, visible, wide),
                        );
                      }
                      return ListTile(
                        title: currentTab == 0
                            ? ChannelTitle(name: item.name, best: liveBest)
                            : Text(item.name),
                        subtitle: liveEntry != null && rows != null
                            ? NowNextLine(channel: liveEntry, scheduler: rows)
                            : null,
                        leading: currentTab == 0
                            ? ChannelLogo(url: item.cover)
                            : Icon(
                                currentTab == 1
                                    ? Icons.movie_outlined
                                    : Icons.video_library_outlined,
                              ),
                        // A estrela fica fora do caminho das setas: com o
                        // comando, para baixo vai de canal em canal (o
                        // favorito está nas opções do leitor).
                        trailing: currentTab == 0 && entryOf(item) != null
                            ? ExcludeFocus(
                                child: favoriteButton(entryOf(item)!),
                              )
                            : const Icon(Icons.chevron_right),
                        // Ao abrir a secção o foco entra logo na lista.
                        autofocus: index == 0,
                        selected: wide && previewItem?.id == item.id,
                        onTap: () => tapItem(item, visible, wide),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
    return Padding(
      padding: phone
          ? const EdgeInsets.fromLTRB(12, 8, 12, 0)
          : const EdgeInsets.all(24),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 280, child: sidebar()),
                const VerticalDivider(width: 32),
                Expanded(child: main),
              ],
            )
          : main,
    );
  }

  final guides = GuideRepository();

  /// Canal em pré-visualização (ecrãs largos).
  XtreamItem? previewItem;

  /// A lista de canais tem a pré-visualização ao lado (último desenho).
  bool previewShown = false;

  /// Ecrã largo + canal: 1.º toque pré-visualiza, 2.º abre em ecrã inteiro.
  void tapItem(XtreamItem item, List<XtreamItem> visible, bool wide) {
    // Cliques repetidos durante a passagem para o ecrã inteiro.
    if (playerGate.busy) return;
    if (wide && item.kind != XtreamKind.series && widget.livePreview) {
      if (previewItem?.id == item.id) {
        maximize(item, visible);
      } else {
        setState(() => previewItem = item);
      }
      return;
    }
    openItem(item, visible);
  }

  /// Fecha a pré-visualização antes do ecrã inteiro: muitas contas só
  /// aceitam uma ligação de cada vez.
  void maximize(XtreamItem item, List<XtreamItem> visible) {
    if (playerGate.busy) return;
    playerGate.opening();
    final entry = previewEntryOf(item);
    if (entry != null) playerHandoff.request(entry.url);
    previewReturn.onOffered = returnListener = (url) {
      if (!mounted) return;
      final active = client;
      for (final candidate in visible) {
        try {
          if (active?.stream(candidate) == url) {
            setState(() => previewItem = candidate);
            return;
          }
        } on XtreamException {
          continue;
        }
      }
    };
    setState(() => previewItem = null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) play(item, visible, false);
    });
  }

  (XtreamClient, String, XtreamKind, Future<List<XtreamItem>>)? _browse;
  int browseEpoch = 0;

  /// Catálogo de filmes ou séries para o destaque e as filas (uma vez por
  /// conta, perfil e tipo; sem grupos bloqueados nem, no perfil Crianças,
  /// adultos).
  Future<List<XtreamItem>> browseItems(
    XtreamClient active, [
    XtreamKind kind = XtreamKind.movie,
  ]) {
    final cached = _browse;
    if (cached != null &&
        identical(cached.$1, active) &&
        cached.$2 == activeProfileId &&
        cached.$3 == kind) {
      return cached.$4;
    }
    final future = allowedCatalog(active, kind);
    _browse = (active, activeProfileId, kind, future);
    return future;
  }

  bool inMyList(XtreamItem item) {
    final active = client;
    return active != null &&
        myList.contains(active.accountKey, item.kind.name, item.id);
  }

  /// Ações comuns de cada capa de filme/série (rato por cima, foco do
  /// comando, toque longo, clique direito ou tecla Menu).
  PosterActions? posterActions(XtreamItem item, List<XtreamItem> visible) {
    final active = client;
    if (active == null || item.kind == XtreamKind.live) return null;
    final series = item.kind == XtreamKind.series;
    return PosterActions(
      playLabel: series ? 'Episódios' : 'Ver',
      onPlay: () => series ? openItem(item, const []) : play(item, visible),
      onDetails: () => unawaited(openDetails(item)),
      onTrailer: () => unawaited(openTrailerOf(item)),
      inList: inMyList(item),
      onToggleList: () => unawaited(toggleMyList(item)),
    );
  }

  Future<void> toggleMyList(XtreamItem item) async {
    final active = client;
    if (active == null) return;
    final added = await myList.toggle(
      active.accountKey,
      item.kind.name,
      item.id,
    );
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            added
                ? tr('«{0}» está na sua lista.', [item.name])
                : tr('«{0}» saiu da sua lista.', [item.name]),
          ),
        ),
      );
  }

  Future<void> openTrailerOf(XtreamItem item) async {
    final active = client;
    if (active == null) return;
    Uri? url;
    try {
      url = (await active.vodInfo(item)).trailerUrl;
    } catch (_) {
      url = null;
    }
    if (!mounted) return;
    // Sem trailer no catálogo: TMDB/YouTube ou pesquisa dentro da app.
    await playTrailerFor(context, item, catalogUrl: url);
  }

  /// Botões da pré-visualização de um filme: Trailer (se o fornecedor o
  /// indicar) e Informações.
  List<Widget> previewActions(XtreamItem item) => [
    // Sempre: sem trailer no catálogo, procura-o (TMDB/YouTube).
    OutlinedButton.icon(
      key: const ValueKey('previa-trailer'),
      onPressed: () => unawaited(openTrailerOf(item)),
      icon: const Icon(Icons.smart_display_outlined),
      label: Text(tr('Trailer')),
    ),
    OutlinedButton.icon(
      key: const ValueKey('previa-info'),
      onPressed: () => unawaited(openDetails(item)),
      icon: const Icon(Icons.info_outline),
      label: Text(tr('Informações')),
    ),
  ];

  PlaylistEntry? vodEntryOf(XtreamItem item) {
    try {
      return PlaylistEntry(title: item.name, url: client!.stream(item));
    } on XtreamException {
      return null;
    }
  }

  /// Fração já vista de um filme (para as barras de "Continuar a ver").
  double? progressOf(XtreamItem item) {
    final entry = item.kind == XtreamKind.movie ? vodEntryOf(item) : null;
    if (entry == null) return null;
    final key = vodKey(entry);
    for (final w in progress.inProgress) {
      if (vodKey(w.entry) == key) return w.fraction;
    }
    return null;
  }

  /// Página do filme, com "Mais parecidos" da mesma categoria.
  Future<void> openDetails(XtreamItem item) async {
    final active = client;
    if (active == null) return;
    final all = await browseItems(
      active,
      item.kind,
    ).catchError((Object _) => <XtreamItem>[]);
    if (!mounted) return;
    final similar = [
      for (final other in all)
        if (other.categoryId == item.categoryId && other.id != item.id) other,
    ].take(20).toList();
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => MovieDetailsScreen(
          item: item,
          loadInfo: contentLanguage.wrap(active.vodInfo),
          progressOf: progressOf,
          similar: similar,
          playLabel: item.kind == XtreamKind.series ? 'Episódios' : 'Ver',
          onPlay: (_, movie) => movie.kind == XtreamKind.series
              ? openItem(movie, const [])
              : play(movie),
          onRestart: (movie) async {
            final entry = vodEntryOf(movie);
            if (entry != null) await progress.forget(entry);
          },
          downloadOf: (movie) {
            if (movie.kind != XtreamKind.movie) return null;
            final entry = vodEntryOf(movie);
            // Conteúdo protegido (adultos/PIN) não fica no aparelho.
            if (entry == null || privateStreams.contains('${entry.url}')) {
              return null;
            }
            return DownloadRequest(entry: entry, cover: movie.cover);
          },
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  /// Entrada a tocar na pré-visualização (canal ou filme).
  PlaylistEntry? previewEntryOf(XtreamItem item) {
    markPrivate([item]);
    if (item.kind == XtreamKind.live) return entryOf(item);
    final active = client;
    if (active == null || item.kind != XtreamKind.movie) return null;
    try {
      return PlaylistEntry(title: item.name, url: active.stream(item));
    } on XtreamException {
      return null;
    }
  }

  /// O filme visto na pré-visualização continua no ecrã inteiro (e em
  /// "Continuar a ver") a partir do mesmo ponto.
  void savePreviewProgress(
    PlaylistEntry entry,
    Duration position,
    Duration duration,
  ) => unawaited(progress.record(entry, position, duration));

  void openItem(XtreamItem item, List<XtreamItem> visible) {
    if (item.kind == XtreamKind.series) {
      if (!isSensitive(item) && !privateMode) unawaited(watchHistory.add(item));
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => EpisodesScreen(
            client: client!,
            series: item,
            onPlay: widget.onPlay,
            onPlayEpisodes: widget.onPlayEpisodes,
            preview: widget.livePreview,
            previewVideoBuilder: widget.previewVideoBuilder,
            progress: progress,
            sensitive: isSensitive(item),
          ),
        ),
      );
    } else {
      play(item, visible);
    }
  }

  WatchProgress get progress => widget.progress ?? watchProgress;
  ParentalControl get parental => widget.parental ?? parentalControl;

  /// "Continuar a ver": filmes e episódios desta conta por acabar.
  List<Widget> continueWatchingTiles() {
    final active = client;
    if (active == null) return const [];
    final account =
        '|${active.base.host}:${active.base.port}|${active.username}|';
    final items = [
      for (final w in progress.inProgress)
        if (vodKey(w.entry).contains(account)) w,
    ].take(5).toList();
    if (items.isEmpty) return const [];
    return [
      Padding(
        padding: EdgeInsets.fromLTRB(16, 24, 16, 4),
        child: Text(
          tr('Continuar a ver'),
          style: TextStyle(fontWeight: FontWeight.w700, color: Brand.accent),
        ),
      ),
      for (final w in items)
        ListTile(
          leading: const Icon(Icons.play_circle_outline),
          title: Text(w.entry.title),
          subtitle: LinearProgressIndicator(value: w.fraction),
          trailing: Text(formatPosition(w.position)),
          onTap: () {
            if (playerGate.tryOpen()) {
              widget.onPlay(context, w.entry.title, w.entry.url);
            }
          },
        ),
    ];
  }

  Future<void> loadProgress() async {
    await progress.load();
    if (mounted) setState(() {});
  }

  /// Catálogo completo por tipo, pedido uma vez por servidor (pesquisa).
  final _fullCatalog = <XtreamKind, Future<List<XtreamItem>>>{};
  XtreamClient? _fullCatalogClient;

  Future<List<XtreamItem>> fullCatalog(XtreamClient active, XtreamKind kind) {
    if (!identical(active, _fullCatalogClient)) {
      _fullCatalog.clear();
      _fullCatalogClient = active;
    }
    return _fullCatalog[kind] ??= active.load(kind).catchError((Object e) {
      _fullCatalog.remove(kind); // Deixa tentar outra vez mais tarde.
      throw e;
    });
  }

  /// Catálogo para a pesquisa, sem os grupos bloqueados pelo controlo
  /// parental (a não ser que a sessão já esteja desbloqueada).
  Future<List<XtreamItem>> allowedCatalog(
    XtreamClient active,
    XtreamKind kind,
  ) async {
    final items = await fullCatalog(active, kind);
    await parental.load();
    if (!kidsProfileActive && (!parental.hasPin || parental.sessionUnlocked)) {
      return items;
    }
    List<XtreamCategory> groups;
    try {
      groups = await active.categories(kind);
    } on XtreamException {
      groups = const [];
    }
    final names = {for (final g in groups) g.id: g.name};
    String key(String id) => '${active.accountKey}|${kind.index}|$id';
    return [
      for (final item in items)
        if (kidsProfileActive
            ? looksForKids(names[item.categoryId] ?? '')
            : !parental.hides(
                key(item.categoryId),
                names[item.categoryId] ?? '',
              ))
          item,
    ];
  }

  void openSearch() {
    final active = client;
    if (active == null) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SearchScreen(
          load: (kind) => allowedCatalog(active, kind),
          onOpen: (searchContext, item, sameKind) {
            if (item.kind == XtreamKind.series) {
              Navigator.push(
                searchContext,
                MaterialPageRoute<void>(
                  builder: (_) => EpisodesScreen(
                    client: active,
                    series: item,
                    onPlay: widget.onPlay,
                    onPlayEpisodes: widget.onPlayEpisodes,
                    sensitive: isSensitive(item),
                  ),
                ),
              );
            } else {
              play(item, sameKind);
            }
          },
        ),
      ),
    );
  }

  /// Grelha do guia dos canais visíveis que o fornecedor liga ao XMLTV.
  void openGuide(List<XtreamItem> visible) {
    final active = client;
    if (active == null) return;
    final items = [
      for (final item in visible)
        if (item.kind == XtreamKind.live && item.epgChannelId.isNotEmpty) item,
    ];
    final channels = [
      for (final item in items)
        if (entryOf(item) case final entry?)
          GuideChannel(entry, item.epgChannelId),
    ];
    if (channels.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Este fornecedor não envia guia para estes canais.'),
          ),
        ),
      );
      return;
    }
    final ids = {for (final c in channels) c.xmltvId};
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => EpgGridScreen(
          channels: channels,
          library: library,
          load: ({bool refresh = false}) =>
              guides.load(active, ids, refresh: refresh),
          onPlay: (gridContext, index) {
            final item = items.firstWhere(
              (i) => i.id == channels[index].entry.epgId,
            );
            play(item, items);
          },
          canReplay: (channel, program) => canReplay(items, channel, program),
          onReplay: (gridContext, channel, program) =>
              replay(gridContext, items, channel, program),
        ),
      ),
    );
  }

  XtreamItem? itemOf(List<XtreamItem> items, GuideChannel channel) {
    for (final item in items) {
      if (item.id == channel.entry.epgId) return item;
    }
    return null;
  }

  /// "Ver de novo": o programa já passou e o servidor guarda o canal.
  bool canReplay(
    List<XtreamItem> items,
    GuideChannel channel,
    EpgProgram program,
  ) {
    final item = itemOf(items, channel);
    return item != null &&
        canCatchUp(program, DateTime.now(), item.archiveDays);
  }

  Future<void> replay(
    BuildContext target,
    List<XtreamItem> items,
    GuideChannel channel,
    EpgProgram program,
  ) async {
    final item = itemOf(items, channel);
    final active = client;
    if (item == null || active == null) return;
    try {
      final url = await active.catchup(item, program);
      if (!target.mounted) return;
      widget.onPlay(target, '${item.name} \u00b7 ${program.title}', url);
    } on XtreamException catch (e) {
      if (!target.mounted) return;
      ScaffoldMessenger.of(
        target,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  /// Conteúdo de um grupo adulto ou bloqueado pelo PIN: nunca fica no
  /// histórico ("Vistos recentemente" e "Continuar a ver").
  bool isSensitive(XtreamItem item) {
    final tab = item.kind.index;
    if (client == null || tab >= categories.length) return false;
    final name =
        categories[tab]
            .where((g) => g.id == item.categoryId)
            .firstOrNull
            ?.name ??
        '';
    return looksAdult(name) ||
        parental.isLocked(
          '${client!.accountKey}|$tab|${item.categoryId}',
          name,
        );
  }

  /// Marca os endereços sensíveis antes de abrir o leitor.
  void markPrivate(Iterable<XtreamItem> items) {
    for (final item in items) {
      if (!isSensitive(item)) continue;
      try {
        privateStreams.add(client!.stream(item).toString());
      } on XtreamException {
        continue;
      }
    }
  }

  /// Categorias da conta por país para a lista rápida do leitor (canais
  /// ou filmes). Respeita grupos escondidos e o controlo parental.
  SwitchCatalog? switchCatalogFor(XtreamItem item) {
    final active = client;
    if (active == null) return null;
    final tab = item.kind == XtreamKind.live ? 0 : 1;
    String key(String id) => '${active.accountKey}|$tab|$id';
    final groups = [
      for (final g in categories[tab])
        if (!library.isGroupHidden(key(g.id)) &&
            !parental.hides(key(g.id), g.name))
          SwitchGroup(id: g.id, name: g.name),
    ];
    if (groups.length < 2) return null;
    Future<List<XtreamItem>>? all;
    return SwitchCatalog(
      groups: groups,
      currentGroupId: item.categoryId,
      load: (id) async {
        all ??= allowedCatalog(active, item.kind);
        final items = await all!;
        final entries = <PlaylistEntry>[];
        for (final i in items) {
          if (i.categoryId != id) continue;
          try {
            entries.add(
              PlaylistEntry(
                title: i.name,
                url: active.stream(i),
                epgId: item.kind == XtreamKind.live ? i.id : null,
                logo: i.cover,
              ),
            );
          } on XtreamException {
            continue;
          }
        }
        return entries;
      },
    );
  }

  void play(
    XtreamItem item, [
    List<XtreamItem> visible = const [],
    bool gated = true,
  ]) {
    // "Ver" clicado várias vezes: um só leitor (não fica outro por baixo).
    if (gated && !playerGate.tryOpen()) return;
    if (item.kind == XtreamKind.live || item.kind == XtreamKind.movie) {
      final catalog = switchCatalogFor(item);
      if (catalog != null) offerSwitchCatalog(catalog);
    }
    markPrivate({item, ...visible});
    if (item.kind == XtreamKind.movie && !isSensitive(item) && !privateMode) {
      unawaited(watchHistory.add(item));
    }
    final onPlayLive = widget.onPlayLive;
    if (item.kind == XtreamKind.live && onPlayLive != null) {
      // Lista de canais visíveis, para trocar de canal dentro do leitor.
      final channels = <PlaylistEntry>[];
      final xmltvIds = <String, String>{};
      var start = 0;
      for (final channel in visible.where((i) => i.kind == XtreamKind.live)) {
        try {
          if (identical(channel, item)) start = channels.length;
          final entry = PlaylistEntry(
            title: channel.name,
            url: client!.stream(channel),
            epgId: channel.id,
            logo: channel.cover,
          );
          channels.add(entry);
          if (channel.epgChannelId.isNotEmpty) {
            xmltvIds[channelKey(entry)] = channel.epgChannelId;
          }
        } on XtreamException {
          continue;
        }
      }
      if (channels.isNotEmpty) {
        final active = client!;
        final liveItems = [
          for (final i in visible)
            if (i.kind == XtreamKind.live) i,
        ];
        // Tecla Guia no leitor: grelha completa desta lista.
        currentGuideContext = xmltvIds.isEmpty
            ? null
            : GuideContext(
                xmltvIds: xmltvIds,
                load: ({bool refresh = false}) => guides.load(
                  active,
                  xmltvIds.values.toSet(),
                  refresh: refresh,
                ),
                canReplay: (channel, program) =>
                    canReplay(liveItems, channel, program),
                onReplay: (gridContext, channel, program) =>
                    replay(gridContext, liveItems, channel, program),
              );
        // Ao voltar do ecrã inteiro o canal continua na pré-visualização.
        previewReturn.onOffered = returnListener = (url) {
          if (!mounted || !previewShown) {
            // Sem pré-visualização no ecrã: o canal pára já.
            unawaited(previewReturn.take(url)?.$1.dispose());
            return;
          }
          for (final candidate in liveItems) {
            try {
              if (active.stream(candidate) == url) {
                setState(() => previewItem = candidate);
                return;
              }
            } on XtreamException {
              continue;
            }
          }
          unawaited(previewReturn.take(url)?.$1.dispose());
        };
        onPlayLive(
          context,
          channels,
          start,
          (entry) => entry.epgId == null
              ? Future.value(const <EpgProgram>[])
              : active.shortEpg(entry.epgId!),
        );
        return;
      }
    }
    // Lista rápida no leitor (OK duplo): os filmes à volta deste.
    if (item.kind == XtreamKind.movie) {
      final movies = [
        for (final i in visible)
          if (i.kind == XtreamKind.movie) i,
      ];
      final active = client!;
      List<PlaylistEntry> entriesOf(List<XtreamItem> list) {
        final at = list.indexWhere((i) => i.id == item.id);
        final (near, _) = windowAround(list, at < 0 ? 0 : at);
        return [for (final m in near) ?vodEntryOf(m)];
      }

      offerSwitchList(
        movies.length > 1
            ? SwitchList(title: tr('Filmes'), entries: entriesOf(movies))
            // Aberto do destaque ou dos detalhes: filmes da mesma categoria.
            : SwitchList(
                title: tr('Filmes'),
                load: () async {
                  final all = await browseItems(active, XtreamKind.movie);
                  return entriesOf([
                    for (final m in all)
                      if (m.categoryId == item.categoryId) m,
                  ]);
                },
              ),
      );
    }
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
    this.onPlayEpisodes,
    this.preview = true,
    this.previewVideoBuilder,
    this.progress,
    this.sensitive = false,
  });
  final XtreamClient client;
  final XtreamItem series;

  /// Série de um grupo adulto ou bloqueado: os episódios não ficam no
  /// histórico.
  final bool sensitive;

  Uri streamOf(XtreamItem episode) {
    final url = client.stream(episode);
    if (sensitive) privateStreams.add(url.toString());
    return url;
  }

  /// Ecrãs largos: episódio a tocar ao lado da lista antes do ecrã inteiro.
  final bool preview;
  final PreviewVideoBuilder? previewVideoBuilder;
  final WatchProgress? progress;
  final void Function(BuildContext, String, Uri) onPlay;
  final EpisodesPlayer? onPlayEpisodes;

  /// Abre o episódio com a lista da série por ordem (temporada, episódio).
  void open(BuildContext context, List<XtreamItem> ordered, XtreamItem item) {
    try {
      final playEpisodes = onPlayEpisodes;
      if (playEpisodes == null) {
        onPlay(context, item.name, streamOf(item));
        return;
      }
      final entries = <PlaylistEntry>[];
      var index = 0;
      for (final episode in ordered) {
        try {
          if (identical(episode, item)) index = entries.length;
          entries.add(
            PlaylistEntry(title: episode.name, url: streamOf(episode)),
          );
        } on XtreamException {
          continue;
        }
      }
      if (entries.isEmpty) {
        onPlay(context, item.name, streamOf(item));
      } else {
        playEpisodes(context, entries, index);
      }
    } on XtreamException catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(series.name)),
    // "Tentar novamente" reconstrói e pede os episódios outra vez.
    body: StatefulBuilder(
      builder: (context, retry) => FutureBuilder<Map<String, List<XtreamItem>>>(
        future: client.episodes(series.id),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return CatalogLoading(client: client);
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            return CatalogErrorView(
              message: error is XtreamException
                  ? error.message
                  : tr('Não foi possível carregar os episódios.'),
              onRetry: () => retry(() {}),
            );
          }
          final groups = snapshot.data ?? {};
          if (groups.isEmpty) {
            return Center(child: Text(tr('Não há episódios disponíveis.')));
          }
          return _SeasonsView(screen: this, groups: groups);
        },
      ),
    ),
  );
}

/// Capa e dados da série à esquerda (ecrãs largos) ou em cima (telemóvel);
/// temporadas em botões e a lista de episódios da temporada escolhida.
class _SeasonsView extends StatefulWidget {
  const _SeasonsView({required this.screen, required this.groups});
  final EpisodesScreen screen;
  final Map<String, List<XtreamItem>> groups;
  @override
  State<_SeasonsView> createState() => _SeasonsViewState();
}

class _SeasonsViewState extends State<_SeasonsView> {
  late final seasons = widget.groups.keys.toList()
    ..sort((a, b) => (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0));
  late String season = seasons.first;

  /// Títulos e sinopses na língua escolhida, por temporada.
  final texts = <String, Map<String, EpisodeText>>{};
  final _askedTexts = <String>{};

  void loadTexts(String s) {
    if (!_askedTexts.add(s)) return;
    final screen = widget.screen;
    unawaited(
      contentLanguage
          .episodeTexts(
            screen.series,
            s,
            widget.groups[s]!,
            seriesInfo: screen.client.vodInfo,
          )
          .then((found) {
            if (mounted && found.isNotEmpty) setState(() => texts[s] = found);
          }),
    );
  }

  /// Episódio em pré-visualização (ecrãs largos).
  XtreamItem? previewItem;

  /// Ao voltar do ecrã inteiro, reabre a pré-visualização do episódio.
  void Function(Uri)? returnListener;

  @override
  void dispose() {
    if (previewReturn.onOffered == returnListener) {
      previewReturn.onOffered = null;
    }
    super.dispose();
  }

  WatchProgress get progress => widget.screen.progress ?? watchProgress;

  PlaylistEntry? entryOf(XtreamItem item) {
    try {
      return PlaylistEntry(title: item.name, url: widget.screen.streamOf(item));
    } on XtreamException {
      return null;
    }
  }

  /// Pedido para descarregar um episódio (null em séries protegidas).
  DownloadRequest? requestFor(XtreamItem item, List<XtreamItem> ordered) {
    if (widget.screen.sensitive) return null;
    final entry = entryOf(item);
    if (entry == null) return null;
    final s = widget.groups.entries
        .firstWhere(
          (g) => g.value.contains(item),
          orElse: () => MapEntry(season, const []),
        )
        .key;
    return DownloadRequest(
      entry: entry,
      cover: widget.screen.series.cover,
      series: widget.screen.series.name,
      season: 'Temporada $s',
      order: ordered.indexOf(item),
    );
  }

  Future<void> downloadAll(
    List<XtreamItem> episodes,
    List<XtreamItem> ordered,
    String what,
  ) async {
    final requests = [for (final e in episodes) ?requestFor(e, ordered)];
    final added = await downloads.add(requests);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          added == 0
              ? tr('{0} já está nas Transferências.', [what])
              : tr('{0} episódios adicionados às Transferências.', [added]),
        ),
      ),
    );
  }

  /// Resumo com IA até ao último episódio visto (nada do que vem depois).
  RecapRequest? recapFor(List<XtreamItem> ordered) {
    if (widget.screen.sensitive) return null;
    final started = {
      for (final w in progress.inProgress) w.entry.url.toString(): w.updated,
    };
    var last = -1;
    DateTime? when;
    for (var i = 0; i < ordered.length; i++) {
      final at = started[entryOf(ordered[i])?.url.toString()];
      if (at != null && (when == null || at.isAfter(when))) {
        when = at;
        last = i;
      }
    }
    if (last < 0) return null;
    final ep = ordered[last];
    final s = widget.groups.entries
        .firstWhere(
          (g) => g.value.contains(ep),
          orElse: () => MapEntry(season, const []),
        )
        .key;
    final n = ep.episode > 0
        ? ep.episode
        : (widget.groups[s] ?? const []).indexOf(ep) + 1;
    final series = widget.screen.series;
    return RecapRequest(
      seriesId: series.id,
      seriesName: series.name,
      year: series.year,
      plot: series.plot,
      upTo: tr('T{0} E{1}', [s, n]),
      language: appLanguage.value == 'en' ? 'English' : 'português de Portugal',
      watched: [for (final e in ordered.take(last + 1)) (e.name, e.plot)],
    );
  }

  Future<void> showRecap(RecapRequest request) async {
    final hasKey =
        await recapService.hasKey() ||
        (await recapService.cached(request) ?? '').isNotEmpty;
    if (!mounted) return;
    final text = hasKey
        ? recapService
              .fetch(request)
              .catchError(
                (Object e) =>
                    tr('Não foi possível fazer o resumo ({0}).', ['$e']),
              )
        : Future.value(
            tr(
              'Para o resumo é preciso uma chave de IA (Gemini ou Groq, grátis). Ponha-a em Definições > Legendas.',
            ),
          );
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Resumo até {0}', [request.upTo])),
        content: SizedBox(
          width: (MediaQuery.sizeOf(context).width - 80).clamp(260.0, 560.0),
          child: FutureBuilder<String>(
            future: text,
            builder: (context, snap) => snap.hasData
                ? SingleChildScrollView(
                    child: Text(
                      snap.data!,
                      style: const TextStyle(fontSize: 17, height: 1.45),
                    ),
                  )
                : const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
          ),
        ),
        actions: [
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('Fechar')),
          ),
        ],
      ),
    );
  }

  /// 1.º toque pré-visualiza; 2.º (ou "Ecrã inteiro") fecha a
  /// pré-visualização e abre o leitor no mesmo ponto.
  void tap(List<XtreamItem> ordered, XtreamItem item, bool withPreview) {
    if (playerGate.busy) return;
    if (!withPreview) {
      widget.screen.open(context, ordered, item);
      return;
    }
    if (previewItem?.id == item.id) {
      maximize(ordered, item);
    } else {
      setState(() => previewItem = item);
    }
  }

  void maximize(List<XtreamItem> ordered, XtreamItem item) {
    if (playerGate.busy) return;
    playerGate.opening();
    final entry = entryOf(item);
    if (entry != null) playerHandoff.request(entry.url);
    previewReturn.onOffered = returnListener = (url) {
      if (!mounted) return;
      for (final candidate in ordered) {
        if (entryOf(candidate)?.url == url) {
          setState(() {
            previewItem = candidate;
            season = widget.groups.entries
                .firstWhere(
                  (g) => g.value.contains(candidate),
                  orElse: () => MapEntry(season, const []),
                )
                .key;
          });
          return;
        }
      }
    };
    setState(() => previewItem = null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.screen.open(context, ordered, item);
    });
  }

  @override
  Widget build(BuildContext context) {
    final series = widget.screen.series;
    final ordered = [for (final s in seasons) ...widget.groups[s]!];
    final episodes = widget.groups[season]!;
    loadTexts(season);
    final seasonTexts = texts[season] ?? const <String, EpisodeText>{};
    final screenWidth = MediaQuery.sizeOf(context).width;
    final wide = screenWidth >= 760;
    final phone = screenWidth < 600;
    final withPreview = screenWidth >= 1100 && widget.screen.preview;
    final chosen = previewItem;
    final chosenEntry = chosen == null ? null : entryOf(chosen);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: wide ? 220 : 120,
          height: wide ? 330 : 180,
          child: PosterCard(
            title: series.name,
            image: series.cover,
            rating: series.rating,
            onTap: () => widget.screen.open(context, ordered, episodes.first),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          tr('{0} {1}   {2} episódios', [
            seasons.length,
            seasons.length == 1 ? tr('temporada') : tr('temporadas'),
            ordered.length,
          ]),
          style: TextStyle(color: Brand.muted),
        ),
        if (recapFor(ordered) case final request?) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const ValueKey('resumo-ia'),
            onPressed: () => showRecap(request),
            icon: const Icon(Icons.auto_stories_outlined),
            label: Text(tr('Resumo até aqui')),
          ),
        ],
        if (!widget.screen.sensitive) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const ValueKey('descarregar-temporada'),
            onPressed: () =>
                downloadAll(episodes, ordered, tr('A temporada {0}', [season])),
            icon: const Icon(Icons.download_outlined),
            label: Text(tr('Descarregar temporada {0}', [season])),
          ),
          if (seasons.length > 1) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('descarregar-serie'),
              onPressed: () => downloadAll(ordered, ordered, tr('A série')),
              icon: const Icon(Icons.download_for_offline_outlined),
              label: Text(tr('Descarregar série inteira')),
            ),
          ],
        ],
      ],
    );
    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in seasons)
              ChoiceChip(
                label: Text(tr('Temporada {0}', [s])),
                selected: s == season,
                onSelected: (_) => setState(() => season = s),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.builder(
            itemCount: episodes.length,
            itemBuilder: (context, i) {
              final item = episodes[i];
              final text = seasonTexts[item.id];
              final number = item.episode > 0 ? item.episode : i + 1;
              final title = (text?.title ?? '').isNotEmpty
                  ? '$number. ${text!.title}'
                  : item.name;
              final plot = (text?.plot ?? '').isNotEmpty
                  ? text!.plot
                  : item.plot;
              return ListTile(
                key: ValueKey('episodio-${item.id}'),
                isThreeLine: plot.isNotEmpty,
                leading: item.cover.isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          width: phone ? 72 : 96,
                          height: phone ? 40 : 54,
                          child: Image.network(
                            item.cover,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              color: Brand.surfaceFocus,
                              alignment: Alignment.center,
                              child: Text('$number'),
                            ),
                          ),
                        ),
                      )
                    : CircleAvatar(
                        backgroundColor: Brand.surfaceFocus,
                        child: Text('$number'),
                      ),
                title: Text(title),
                subtitle: plot.isEmpty
                    ? null
                    : Text(
                        plot,
                        maxLines: phone ? 3 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Brand.muted),
                      ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (requestFor(item, ordered) case final request?)
                      ExcludeFocus(
                        child: DownloadButton(request: request, compact: true),
                      ),
                    const Icon(Icons.play_arrow),
                  ],
                ),
                selected: withPreview && chosen?.id == item.id,
                onTap: () => tap(ordered, item, withPreview),
              );
            },
          ),
        ),
      ],
    );
    return Padding(
      padding: phone
          ? const EdgeInsets.fromLTRB(12, 8, 12, 0)
          : const EdgeInsets.all(24),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                info,
                const SizedBox(width: 32),
                Expanded(child: list),
                if (withPreview) ...[
                  const SizedBox(width: 24),
                  SizedBox(
                    width: (screenWidth * 0.34).clamp(340.0, 640.0),
                    child: chosen == null || chosenEntry == null
                        ? const PreviewPlaceholder(text: previewEpisodeHint)
                        : ChannelPreview(
                            channel: chosenEntry,
                            live: false,
                            startAt: progress.resumeAt(chosenEntry),
                            onStopped: (entry, position, duration) => unawaited(
                              progress.record(entry, position, duration),
                            ),
                            videoBuilder: widget.screen.previewVideoBuilder,
                            onMaximize: () => maximize(ordered, chosen),
                          ),
                  ),
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                info,
                const SizedBox(height: 16),
                Expanded(child: list),
              ],
            ),
    );
  }
}
