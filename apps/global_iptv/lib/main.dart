import 'dart:async';
import 'dart:io' show Platform;

// media_kit_video ainda usa os widgets Material do SDK; migrar em conjunto.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'core/backup_sources.dart';
import 'core/catchup.dart';
import 'core/channel_library.dart';
import 'core/content_language.dart';
import 'core/downloads.dart';
import 'core/audio_prefs.dart';
import 'core/audio_session.dart' show audioSession;
import 'core/audio_session.dart' as audio show AudioTrack;
import 'core/local_library.dart';
import 'core/local_thumbs.dart';
import 'core/local_metadata.dart';
import 'core/epg.dart';
import 'core/m3u.dart';
import 'core/media_controls.dart';
import 'core/pip.dart';
import 'core/playback_prefs.dart';
import 'core/player_factory.dart';
import 'core/profile_scope.dart';
import 'core/profiles.dart';
import 'core/reminders.dart';
import 'core/watch_progress.dart';
import 'core/catalog_cache.dart';
import 'core/stream_quality.dart';
import 'core/trailer_finder.dart';
import 'core/xtream.dart';
import 'subtitles/movie_hash.dart';
import 'subtitles/subtitle_settings.dart';
import 'subtitles/subtitle_file.dart';
import 'subtitles/subtitle_import.dart';
import 'subtitles/subtitle_search.dart';
import 'subtitles/subtitle_translate_dialog.dart';
import 'subtitles/subtitle_translate.dart';
import 'subtitles/translation_cache.dart';
import 'subtitles/subtitle_providers.dart';
import 'tv/mobile_fullscreen.dart';
import 'tv/downloads_screen.dart';
import 'tv/audio_player_screen.dart';
import 'core/listen_history.dart';
import 'core/start_prefs.dart';
import 'core/operator_config.dart';
import 'core/usage_stats.dart';
import 'tv/operator_messages.dart';
import 'core/podcasts.dart' show PodcastStore;
import 'core/category_info.dart';
import 'core/night_mode.dart';
import 'core/series_memory.dart';
import 'core/user_country.dart';
import 'tv/brand.dart';
import 'tv/country_settings.dart';
import 'tv/radio_screen.dart';
import 'tv/podcasts_screen.dart';
import 'tv/sound_settings.dart';
import 'tv/local_screen.dart';
import 'tv/epg_grid.dart';
import 'tv/error_card.dart';
import 'tv/history_dialog.dart';
import 'tv/home_nav.dart';
import 'tv/home_widgets.dart';
import 'tv/live_playback.dart';
import 'tv/mini_guide.dart';
import 'tv/mini_window.dart';
import 'tv/floating_player.dart';
import 'package:window_manager/window_manager.dart';
import 'tv/monitor_window.dart';
import 'tv/multiview.dart';
import 'tv/next_episode.dart';
import 'tv/player_options.dart';
import 'tv/poster_grid.dart';
import 'tv/profiles_screen.dart';
import 'tv/reminder_watcher.dart';
import 'tv/settings_screen.dart';
import 'tv/touch_gestures.dart';
import 'tv/tv_navigation.dart';
import 'tv/tv_player_keys.dart';
import 'tv/player_stats.dart';
import 'cast/cast_dialog.dart';
import 'cast/cast_target.dart';
import 'tv/desktop_fullscreen.dart';
import 'tv/quick_switch.dart';
import 'tv/quality_badge.dart';
import 'tv/zap_stats.dart';
import 'xtream_screen.dart';
import 'l10n/strings.dart';
import 'l10n/language_screen.dart';
import 'core/app_update.dart';
import 'core/background_keeper.dart';
import 'core/error_log.dart';
import 'tv/update_dialog.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  // Erros ficam num registo local (sem credenciais) para o suporte.
  errorLog.install(version: appVersion);
  await initMiniWindow();
  // Língua da interface (ou a escolhida no instalador do Windows).
  // País (fuso horário já; localização só se o utilizador deixar).
  await userCountry.load().timeout(
    const Duration(seconds: 4),
    onTimeout: () {},
  );
  preferredCountry = userCountry.code;
  userCountry.addListener(() => preferredCountry = userCountry.code);
  // Modo noite (19h–7h por omissão): cores mais escuras e quentes.
  await nightMode.load().timeout(const Duration(seconds: 2), onTimeout: () {});
  await loadAppLanguage();
  // Procura versões novas (uma vez por dia, só na janela principal).
  autoUpdateChecks = true;
  // Cópia local dos catálogos: as secções abrem logo e atualizam depois.
  defaultCatalogCache = CatalogDiskCache();
  // Qualidade escolhida (Automática por defeito) antes do 1.º canal.
  unawaited(qualityPrefs.load());
  // Retoma transferências e gravações agendadas.
  unawaited(downloads.load());
  // Android: gravações e transferências continuam com a app fechada.
  BackgroundKeeper(
    downloads,
    onHostClosed: () =>
        appNavigator.currentState?.popUntil((route) => route.isFirst),
  ).start();
  // Língua dos títulos/descrições e chaves (TMDB, IA) que ela usa.
  unawaited(contentLanguage.load());
  unawaited(trailerFinder.load());
  unawaited(audioPrefs.load());
  unawaited(audioPrefs.probe());
  unawaited(subtitleSettings.load());
  // Conteúdo local (discos, pens, cartões SD): índice guardado no aparelho.
  localLibrary.onCatalog = localMetadata.apply;
  watchProgress.onRecord = localLibrary.recordWatch;
  // Android: controlos no ecrã de bloqueio, notificação e auscultadores.
  MediaControlsBridge(audioSession).start();
  audioSession.onProgress = (path, position, duration) =>
      localLibrary.recordWatch(
        PlaylistEntry(title: '', url: Uri.file(path)),
        position,
        duration,
      );
  // "Continuar a ouvir": rádio, podcasts, música e audiolivros.
  audioSession.onListen = (track, position, duration, done, book, queue) =>
      unawaited(
        listenHistory.record(
          track,
          position: position,
          duration: duration,
          done: done,
          audiobook: book,
          queue: queue,
        ),
      );
  unawaited(localLibrary.load());
  localLibrary.startAutoScan();
  unawaited(
    Future.wait([
      localMetadata.load(),
      localThumbs.load(),
    ]).then((_) => localLibrary.refreshCatalog()),
  );
  // PC: janela de um canal aberta noutro monitor (a partir do multiview).
  final request = MiniWindow.isDesktopWindow
      ? readChannelWindowArgs(args)
      : null;
  if (request != null) {
    await placeChannelWindow(request);
    runApp(
      GlobalIptv(
        home: PlayerScreen.live(
          channels: request.channels,
          index: request.index,
          epg: epgFromUrl,
        ),
      ),
    );
    return;
  }
  runApp(const GlobalIptv());
}

/// Navegador da app, para abrir um canal a partir de um lembrete.
final appNavigator = GlobalKey<NavigatorState>();

class GlobalIptv extends StatefulWidget {
  const GlobalIptv({super.key, this.home});

  /// Outro ecrã inicial (janela de canal noutro monitor: sem lembretes,
  /// que já aparecem na janela principal).
  final Widget? home;

  @override
  State<GlobalIptv> createState() => _GlobalIptvState();
}

class _GlobalIptvState extends State<GlobalIptv> {
  Widget? get home => widget.home;

  @override
  void initState() {
    super.initState();
    appLanguage.addListener(_languageChanged);
    nightMode.addListener(_nightChanged);
    if (autoUpdateChecks && widget.home == null && appUpdater.supported) {
      unawaited(_checkUpdates());
    }
    if (autoUpdateChecks && widget.home == null) {
      unawaited(_checkOperator());
    }
  }

  /// Mensagens do operador: mostra-as no ecrã inicial, nunca por cima de
  /// um vídeo (ficam para a próxima abertura).
  Future<void> _checkOperator() async {
    unawaited(usageStats.sendPending(version: appVersion));
    await operatorConfig.load();
    await Future<void>.delayed(const Duration(seconds: 5));
    await operatorConfig.refresh();
    final navigator = appNavigator.currentState;
    if (!mounted || navigator == null) return;
    if (navigator.canPop() || !appLanguageChosen.value) return;
    await showPendingOperatorNotices(
      navigator.context,
      operatorConfig,
      version: appVersion,
    );
  }

  /// Versão nova: avisa no ecrã inicial (nunca por cima de um vídeo).
  Future<void> _checkUpdates() async {
    await Future<void>.delayed(const Duration(seconds: 8));
    final release = await appUpdater.checkDaily(appVersion);
    final navigator = appNavigator.currentState;
    if (release == null || !mounted || navigator == null) return;
    if (navigator.canPop() || !appLanguageChosen.value) return;
    await showUpdateDialog(navigator.context, release);
  }

  @override
  void dispose() {
    appLanguage.removeListener(_languageChanged);
    nightMode.removeListener(_nightChanged);
    super.dispose();
  }

  /// Nova língua: reconstrói todos os ecrãs abertos (sem os fechar).
  void _languageChanged() {
    void visit(Element element) {
      element.markNeedsBuild();
      element.visitChildren(visit);
    }

    if (mounted) (context as Element).visitChildren(visit);
  }

  /// Modo noite mudou: novo tema e todas as cores da marca redesenhadas.
  void _nightChanged() {
    if (!mounted) return;
    setState(() {});
    _languageChanged();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'GLOBAL IPTV',
    debugShowCheckedModeBanner: false,
    // PC: arrastar com o rato também desliza listas e filas.
    scrollBehavior: const MaterialScrollBehavior().copyWith(
      dragDevices: PointerDeviceKind.values.toSet(),
    ),
    theme: appTheme(),
    navigatorKey: appNavigator,
    builder: (context, child) => FloatingPlayerLayer(
      child: TvNavigation(
        child: home != null
            ? child!
            : ReminderWatcher(onWatch: openReminder, child: child!),
      ),
    ),
    home: home ?? const LanguageGate(child: HomeScreen()),
  );
}

/// Transição curta entre ecrãs no PC: o novo ecrã aparece por cima em
/// esmaecimento rápido, sem mudar de tamanho nem de posição.
class QuickFadeTransitions extends PageTransitionsBuilder {
  const QuickFadeTransitions();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 160);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 120);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
    child: child,
  );
}

/// Tema da app (azul + laranja da marca, letra Noto Sans).
ThemeData appTheme() => tvTheme(
  ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: Brand.font,
    // Mínimos para ler a 3 m (Amazon Fire TV: corpo >= 14sp; Material: 11-12).
    textTheme: const TextTheme(
      labelSmall: TextStyle(fontSize: 12.5),
      bodySmall: TextStyle(fontSize: 13),
      labelMedium: TextStyle(fontSize: 13),
    ),
    scaffoldBackgroundColor: Brand.bg,
    // PC: entre ecrãs só um esmaecimento curto (o "zoom" do Windows
    // fazia saltar a imagem ao entrar e sair do leitor).
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.windows: QuickFadeTransitions(),
        TargetPlatform.linux: QuickFadeTransitions(),
        TargetPlatform.macOS: QuickFadeTransitions(),
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
      },
    ),
    colorScheme: ColorScheme.dark(
      primary: Brand.primary,
      onPrimary: Brand.onPrimary,
      primaryContainer: Brand.primaryContainer,
      onPrimaryContainer: Brand.ink,
      secondary: Brand.primary,
      onSecondary: Brand.onPrimary,
      secondaryContainer: Brand.primaryContainer,
      onSecondaryContainer: Brand.ink,
      tertiary: Brand.accent,
      onTertiary: Brand.onAccent,
      error: Brand.danger,
      surface: Brand.bg,
      onSurface: Brand.ink,
      onSurfaceVariant: Brand.muted,
      surfaceContainerLowest: Brand.bg,
      surfaceContainerLow: Brand.bgDeep,
      surfaceContainer: Brand.surfaceBar,
      surfaceContainerHigh: Brand.surface,
      surfaceContainerHighest: Brand.surfaceFocus,
      outline: Brand.outline,
      outlineVariant: Brand.outlineVariant,
    ),
  ),
);

/// "Ver agora" num lembrete: abre o canal em direto, com o mini-guia.
void openReminder(Reminder reminder) {
  unawaited(
    appNavigator.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen.live(
          channels: [reminder.channel],
          index: 0,
          epg: epgFromUrl,
        ),
      ),
    ),
  );
}

/// Guia de um canal Xtream a partir do próprio URL (`/live/<u>/<p>/<id>.ts`),
/// usado em "Continuar", onde a ligação Xtream ainda não está aberta.
Future<List<EpgProgram>> epgFromUrl(PlaylistEntry channel) async {
  final url = channel.url;
  final segments = url.pathSegments;
  final live = segments.lastIndexOf('live');
  final id = channel.epgId;
  if (live < 0 || segments.length != live + 4 || id == null) return const [];
  final client = XtreamClient(
    server: url
        .replace(pathSegments: segments.sublist(0, live), query: null)
        .toString(),
    username: segments[live + 1],
    password: segments[live + 2],
  );
  try {
    return await client.shortEpg(id);
  } finally {
    client.close();
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<PlaylistEntry> entries = [];
  String query = '';

  /// Último canal visto, para o botão "Continuar".
  PlaylistEntry? lastChannel;
  final continueFocus = FocusNode(debugLabel: 'continuar');

  /// Deslocamento do ecrã inicial (botão "Voltar ao topo").
  final homeScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    unawaited(startUp());
    localLibrary.news.addListener(showLocalNews);
  }

  /// "Conteúdo novo em FILMES: 3 Filmes" depois de uma leitura em
  /// segundo plano.
  void showLocalNews() {
    final n = localLibrary.news.value;
    if (n == null || !mounted) return;
    localLibrary.news.value = null;
    final parts = [
      for (final e in n.counts.entries) '${e.value} ${tr(e.key.label)}',
    ].join(', ');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(tr('Conteúdo novo em {0}: {1}', [n.source, parts])),
        action: SnackBarAction(
          label: tr('Ver'),
          onPressed: () => unawaited(openLocal()),
        ),
      ),
    );
  }

  /// Perfil primeiro ("Quem está a ver?" se houver vários), depois o
  /// destaque e as filas desse perfil.
  Future<void> startUp() async {
    await profileStore.load();
    if (profileStore.shouldAsk && mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute<bool>(builder: (_) => const ProfilesScreen()),
      );
    }
    if (mounted) await refreshLastChannel(focus: true);
    if (mounted && userCountry.ready && !userCountry.asked) {
      await askForCountry(context);
    }
    // Como uma box de operador: liga logo no último canal (opção).
    await startPrefs.load();
    if (mounted &&
        shouldOpenLastChannel(
          enabled: startPrefs.openLastChannel,
          hasLastChannel: lastChannel != null,
        )) {
      await continueWatching();
    }
  }

  @override
  void dispose() {
    localLibrary.news.removeListener(showLocalNews);
    homeScroll.dispose();
    continueFocus.dispose();
    super.dispose();
  }

  Future<void> refreshLastChannel({bool focus = false}) async {
    await channelLibrary.load();
    if (!mounted) return;
    setState(() {
      if (!identical(lastChannel, channelLibrary.lastChannel)) {
        heroProgram = null;
      }
      lastChannel = channelLibrary.lastChannel;
    });
    unawaited(loadHomeExtras());
    // Com um canal recente, o primeiro OK do comando continua a ver.
    if (focus && lastChannel != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) continueFocus.requestFocus();
      });
    }
  }

  Future<void> continueWatching() async {
    final recents = channelLibrary.recents;
    if (recents.isEmpty) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            PlayerScreen.live(channels: recents, index: 0, epg: epgFromUrl),
      ),
    );
    await refreshLastChannel();
  }

  void playDemo() {
    final demo = PlaylistEntry(
      title: tr('Vídeo de demonstração'),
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
        title: Text(tr('Adicionar lista M3U')),
        content: SizedBox(
          width: 560,
          child: TextField(
            controller: input,
            autofocus: true,
            minLines: 6,
            maxLines: 12,
            decoration: InputDecoration(
              hintText: tr('Cole aqui o conteúdo da sua lista M3U'),
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Cancelar')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, input.text),
            child: Text(tr('Adicionar')),
          ),
        ],
      ),
    );
    if (!mounted || text == null) return;
    final parsed = parseM3u(text);
    if (parsed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Não foram encontradas entradas HTTP ou HTTPS válidas.'),
          ),
        ),
      );
      return;
    }
    setState(() => entries = parsed);
    // A lista fica por baixo das filas: leva o foco e a vista até ela.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = m3uSection.currentContext;
      if (target != null && target.mounted) {
        unawaited(
          Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 250),
          ),
        );
      }
    });
  }

  final m3uSection = GlobalKey(debugLabel: 'lista-m3u');

  /// Programa a dar no último canal (destaque do topo).
  EpgProgram? heroProgram;
  List<WatchEntry> vodInProgress = [];
  List<Listened> listening = [];

  Future<void> loadHomeExtras() async {
    await listenHistory.load();
    if (mounted) setState(() => listening = listenHistory.visible);
    await watchProgress.load();
    if (mounted) setState(() => vodInProgress = watchProgress.inProgress);
    final last = lastChannel;
    if (last == null) return;
    try {
      final programs = await epgFromUrl(last);
      final (current, _) = nowAndNext(programs, DateTime.now());
      if (mounted && identical(last, lastChannel)) {
        setState(() => heroProgram = current);
      }
    } catch (_) {
      // Sem guia: o destaque mostra só o canal.
    }
  }

  /// Abre o Xtream (opcionalmente já numa secção) e, no regresso, atualiza
  /// o destaque, os recentes e o "Continuar a ver".
  Future<void> openXtream([int? section]) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => XtreamScreen(
          initialSection: section,
          onPlay: (context, title, url) => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => PlayerScreen(
                entry: PlaylistEntry(title: title, url: url),
              ),
            ),
          ),
          onPlayEpisodes: (context, episodes, index) => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => PlayerScreen.episodes(
                episodes: episodes,
                episodeIndex: index,
              ),
            ),
          ),
          onPlayLive: (context, channels, index, epg) => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) =>
                  PlayerScreen.live(channels: channels, index: index, epg: epg),
            ),
          ),
        ),
      ),
    );
    await refreshLastChannel();
  }

  Future<void> playRecent(int index) async {
    if (!playerGate.tryOpen()) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen.live(
          channels: channelLibrary.recents,
          index: index,
          epg: epgFromUrl,
        ),
      ),
    );
    await refreshLastChannel();
  }

  Future<void> resumeVod(WatchEntry item) async {
    if (!playerGate.tryOpen()) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => PlayerScreen(entry: item.entry)),
    );
    await refreshLastChannel();
  }

  Widget header(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < 600;
    // Menu na sua própria linha abaixo de 1500 px: assim não encolhe e
    // continua legível a 3 m (TV a 1280x720).
    final compactNav = width < 1500;
    final profile = profileStore.active;
    final bar = Row(
      children: [
        // Logótipo e menu ocupam todo o espaço livre (alinhados à esquerda):
        // os botões da direita ficam encostados à margem do destaque. Em
        // janelas estreitas encolhem em vez de transbordar.
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset('assets/logo.png', width: 44, height: 44),
                  const SizedBox(width: 10),
                  Text(
                    'GLOBAL',
                    style: TextStyle(
                      fontSize: narrow ? 20 : 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                  Text(
                    tr(' IPTV'),
                    style: TextStyle(
                      fontSize: narrow ? 20 : 24,
                      fontWeight: FontWeight.w800,
                      color: Brand.primary,
                    ),
                  ),
                  if (!compactNav) ...[
                    const SizedBox(width: 28),
                    HomeNavBar(onSelect: onNav),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        // Telemóvel: "Adicionar lista" fica nas Definições.
        if (!narrow)
          TextButton.icon(
            onPressed: addPlaylist,
            icon: const Icon(Icons.playlist_add),
            label: Text(tr('Adicionar lista')),
          ),
        if (devTools)
          IconButton(
            tooltip: tr('Diagnóstico'),
            icon: const Icon(Icons.speed),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ZapStatsScreen()),
            ),
          ),
        IconButton(
          key: const ValueKey('modo-anonimo'),
          tooltip: privateMode ? 'Modo anónimo ligado' : tr('Modo anónimo'),
          onPressed: togglePrivate,
          isSelected: privateMode,
          color: privateMode ? Brand.accent : null,
          icon: Icon(
            privateMode ? Icons.visibility_off : Icons.visibility_off_outlined,
          ),
        ),
        IconButton(
          tooltip: tr('Definições'),
          onPressed: openSettings,
          icon: const Icon(Icons.settings_outlined),
        ),
        const SizedBox(width: 4),
        Tooltip(
          message: tr('Utilizadores: {0}', [profile.name]),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => openProfiles(),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: ProfileAvatar(
                name: profile.name,
                color: Color(profile.colorValue),
                kids: profile.kids,
                size: 36,
              ),
            ),
          ),
        ),
        // O telemóvel já mostra as horas na barra de estado.
        if (!narrow) ...[const SizedBox(width: 12), const HomeClock()],
      ],
    );
    // Telemóvel: o menu vai para a barra de baixo (homePhoneNav).
    if (!compactNav || narrow) return bar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        bar,
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: HomeNavBar(onSelect: onNav),
        ),
      ],
    );
  }

  /// Menu principal.
  void onNav(HomeNav item) {
    switch (item) {
      case HomeNav.home:
        break;
      case HomeNav.live:
        unawaited(openXtream(0));
      case HomeNav.movies:
        unawaited(openXtream(1));
      case HomeNav.series:
        unawaited(openXtream(2));
      case HomeNav.search:
        unawaited(openXtream(searchSection));
      case HomeNav.downloads:
        unawaited(openDownloads());
      case HomeNav.local:
        unawaited(openLocal());
    }
  }

  /// Conteúdo local: filmes e séries de discos, pens e cartões SD.
  Future<void> openLocal() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => LocalLibraryScreen(
        onPlay: (context, entries, index) => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => entries.length > 1
                ? PlayerScreen.episodes(episodes: entries, episodeIndex: index)
                : PlayerScreen(entry: entries[index]),
          ),
        ),
      ),
    ),
  );

  /// Transferências e gravações (funciona sem internet).
  Future<void> openDownloads() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => DownloadsScreen(
        onPlay: (context, entries, index) => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => entries.length > 1
                ? PlayerScreen.episodes(episodes: entries, episodeIndex: index)
                : PlayerScreen(entry: entries[index]),
          ),
        ),
      ),
    ),
  );

  Future<void> openSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          onProfiles: () => openProfiles(manage: true),
          onAccounts: openXtream,
          onAddPlaylist: () {
            Navigator.pop(context);
            unawaited(addPlaylist());
          },
          onPrivacyChanged: () => unawaited(refreshLastChannel()),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> openProfiles({bool manage = false}) async {
    await Navigator.push(
      context,
      MaterialPageRoute<bool>(builder: (_) => ProfilesScreen(manage: manage)),
    );
    if (!mounted) return;
    setState(() {});
    await refreshLastChannel();
  }

  Widget hero(BuildContext context) {
    final last = lastChannel;
    if (last == null) {
      return HomeHero(
        label: tr('Bem-vindo'),
        title: tr('A sua televisão, à sua maneira.'),
        subtitle: tr(
          'Ligue a sua conta para ver canais em direto, filmes e séries.',
        ),
        actions: [
          FilledButton.icon(
            // Primeiro foco do comando da TV ao abrir a app.
            autofocus: true,
            onPressed: openXtream,
            icon: const Icon(Icons.link),
            label: Text(tr('Ligar Xtream')),
          ),
          OutlinedButton.icon(
            onPressed: playDemo,
            icon: const Icon(Icons.play_arrow),
            label: Text(tr('Ver vídeo de demonstração')),
          ),
        ],
      );
    }
    return HomeHero(
      label: tr('Continuar a ver'),
      title: last.title,
      program: heroProgram,
      actions: [
        FilledButton.icon(
          // Com um canal recente, o primeiro OK do comando continua a ver.
          focusNode: continueFocus,
          onPressed: continueWatching,
          icon: const Icon(Icons.play_arrow),
          label: Text(tr('Ver agora')),
        ),
        OutlinedButton.icon(
          onPressed: () => openXtream(0),
          icon: const Icon(Icons.live_tv),
          label: Text(tr('Todos os canais')),
        ),
      ],
    );
  }

  Widget manageButton(String id, VoidCallback onPressed) => TextButton.icon(
    key: ValueKey('gerir-$id'),
    onPressed: onPressed,
    icon: const Icon(Icons.edit_outlined, size: 18),
    label: Text(tr('Gerir')),
  );

  /// Tirar canais dos vistos (privacidade).
  Future<void> manageRecents() async {
    final recents = channelLibrary.recents;
    await showHistoryDialog(
      context,
      title: tr('Vistos recentemente'),
      items: [
        for (final r in recents.take(12))
          HistoryItem(title: r.title, icon: Icons.tv),
      ],
      onRemove: (i) => channelLibrary.removeRecent(recents[i]),
      onClearAll: channelLibrary.clearRecents,
    );
    await refreshLastChannel();
  }

  /// Volta a tocar o que se ouvia, no mesmo ponto (rádio: em direto).
  Future<void> resumeListening(Listened item) async {
    PodcastStore? podcasts;
    if (item.kind == ListenKind.podcast) {
      podcasts = PodcastStore();
      await podcasts.load();
    }
    var resume = item.live ? Duration.zero : item.position;
    final saved = podcasts?.resumeFor(item.path) ?? Duration.zero;
    if (saved > resume) resume = saved;
    final track = item.toTrack(
      onProgress: podcasts == null
          ? null
          : (position, duration, done) =>
                podcasts!.record(item.path, position, duration, done),
    );
    // Álbum ou livro: volta com a fila toda, na faixa onde estava.
    final queue = item.queue.contains(item.path)
        ? [
            for (final path in item.queue)
              path == item.path ? track : localAudioTrack(path, item),
          ]
        : [track];
    try {
      await audioSession.playQueue(
        queue,
        queue.indexOf(track),
        audiobook: item.audiobook,
        resume: resume,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(tr('Não foi possível tocar.'))));
      }
      return;
    }
    if (mounted) await NowPlayingScreen.open(context);
    await refreshLastChannel();
  }

  /// Faixa do álbum a partir do disco (nome e capa da biblioteca local).
  static audio.AudioTrack localAudioTrack(String path, Listened from) {
    String? title;
    for (final t in localLibrary.catalog.titles) {
      if (t is LocalShow) {
        for (final e in t.episodes) {
          if (e.video.path == path) title = e.title;
        }
      } else if (t.videos.any((v) => v.path == path)) {
        title = t.title;
      }
      if (title != null) break;
    }
    if (title == null) {
      final name = path.split(RegExp(r'[\\/]')).last;
      final dot = name.lastIndexOf('.');
      title = dot > 0 ? name.substring(0, dot) : name;
    }
    return audio.AudioTrack(
      path: path,
      title: title,
      subtitle: from.subtitle,
      group: from.group,
      cover: from.cover,
    );
  }

  static IconData listenIcon(Listened item) => switch (item.kind) {
    ListenKind.radio => Icons.radio,
    ListenKind.podcast => Icons.podcasts,
    ListenKind.local =>
      item.audiobook ? Icons.menu_book_outlined : Icons.music_note,
  };

  String listenSubtitle(Listened item) {
    if (item.live) return tr('Rádio em direto');
    if (item.duration > Duration.zero) {
      return tr('Faltam {0}', [formatPosition(item.remaining)]);
    }
    return item.subtitle;
  }

  /// Tirar rádios, episódios e faixas do "Continuar a ouvir".
  Future<void> manageListening() async {
    final items = listening.take(12).toList();
    await showHistoryDialog(
      context,
      title: tr('Continuar a ouvir'),
      items: [
        for (final l in items)
          HistoryItem(
            title: l.title,
            subtitle: listenSubtitle(l),
            icon: listenIcon(l),
          ),
      ],
      onRemove: (i) => listenHistory.remove(items[i].path),
      onClearAll: listenHistory.clear,
    );
    await refreshLastChannel();
  }

  /// Tirar filmes/episódios do "Continuar a ver".
  Future<void> manageProgress() async {
    final items = vodInProgress.take(12).toList();
    await showHistoryDialog(
      context,
      title: tr('Continuar a ver'),
      items: [
        for (final w in items)
          HistoryItem(
            title: w.entry.title,
            subtitle: tr('Faltam {0}', [
              formatPosition(w.duration - w.position),
            ]),
            icon: Icons.movie_outlined,
          ),
      ],
      onRemove: (i) => watchProgress.forget(items[i].entry),
      onClearAll: watchProgress.clearAll,
    );
    await refreshLastChannel();
  }

  void togglePrivate() {
    setState(() => privateMode = !privateMode);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          privateMode
              ? tr(
                  'Modo anónimo ligado: nada fica no histórico até fechar a app.',
                )
              : tr('Modo anónimo desligado.'),
        ),
      ),
    );
  }

  List<Widget> rows(BuildContext context) {
    final recents = channelLibrary.recents;
    return [
      HomeGrid(
        title: tr('Explorar'),
        children: [
          HomeTile(
            width: double.infinity,
            title: tr('TV em direto'),
            subtitle: tr('Canais e guia'),
            icon: Icons.live_tv,
            onPressed: () => openXtream(0),
          ),
          HomeTile(
            width: double.infinity,
            title: tr('Filmes'),
            subtitle: tr('Por categoria'),
            icon: Icons.movie_outlined,
            onPressed: () => openXtream(1),
          ),
          HomeTile(
            width: double.infinity,
            title: tr('Séries'),
            subtitle: tr('Temporadas e episódios'),
            icon: Icons.video_library_outlined,
            onPressed: () => openXtream(2),
          ),
          HomeTile(
            key: const Key('inicio-conteudo-local'),
            width: double.infinity,
            title: tr('Conteúdo local'),
            subtitle: tr('Discos, pens e cartões SD'),
            icon: Icons.sd_storage_outlined,
            accent: const Color(0xff4fc3f7),
            onPressed: openLocal,
          ),
          if (!kidsProfileActive)
            HomeTile(
              key: const Key('inicio-radio'),
              width: double.infinity,
              title: tr('Rádio'),
              subtitle: tr('Estações de Cabo Verde e do mundo'),
              icon: Icons.radio,
              accent: Brand.primary,
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const RadioScreen()),
              ),
            ),
          if (!kidsProfileActive)
            HomeTile(
              key: const Key('inicio-podcasts'),
              width: double.infinity,
              title: tr('Podcasts'),
              subtitle: tr('Programas e episódios por RSS'),
              icon: Icons.podcasts,
              accent: Brand.primary,
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const PodcastsScreen()),
              ),
            ),
          HomeTile(
            width: double.infinity,
            title: tr('As minhas contas'),
            subtitle: tr('Xtream guardadas'),
            icon: Icons.manage_accounts_outlined,
            accent: Brand.accent,
            onPressed: openXtream,
          ),
        ],
      ),
      if (recents.isNotEmpty)
        HomeRow(
          title: tr('Vistos recentemente'),
          action: manageButton('vistos', manageRecents),
          children: [
            for (var i = 0; i < recents.length && i < 12; i++)
              HomeTile(
                title: recents[i].title,
                subtitle: i == 0 ? 'Último canal' : null,
                icon: Icons.tv,
                logo: recents[i].logo,
                badge: channelLibrary.isFavorite(recents[i])
                    ? Icons.star
                    : null,
                onPressed: () => playRecent(i),
              ),
          ],
        ),
      if (vodInProgress.isNotEmpty)
        HomeRow(
          title: tr('Continuar a ver'),
          action: manageButton('continuar', manageProgress),
          children: [
            for (final item in vodInProgress.take(12))
              HomeTile(
                width: 268,
                title: item.entry.title,
                subtitle: tr('Faltam {0}', [
                  formatPosition(item.duration - item.position),
                ]),
                icon: Icons.movie_outlined,
                progress: item.fraction,
                onPressed: () => resumeVod(item),
              ),
          ],
        ),
      if (listening.isNotEmpty)
        HomeRow(
          title: tr('Continuar a ouvir'),
          action: manageButton('ouvir', manageListening),
          children: [
            for (final item in listening.take(12))
              HomeTile(
                key: ValueKey('ouvir-${item.path.hashCode}'),
                width: 268,
                title: item.title,
                subtitle: listenSubtitle(item),
                icon: listenIcon(item),
                logo: item.cover != null && item.cover!.startsWith('http')
                    ? item.cover!
                    : '',
                progress: item.fraction,
                onPressed: () => resumeListening(item),
              ),
          ],
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final visible = entries
        .where((entry) => entry.title.toLowerCase().contains(query))
        .toList(growable: false);
    return CallbackShortcuts(
      bindings: searchShortcuts(() => onNav(HomeNav.search)),
      child: homeScaffold(visible),
    );
  }

  /// Telemóvel: menu na barra de baixo, ao alcance do polegar (como nas
  /// apps de streaming), em vez da fila do topo pensada para a TV.
  Widget homePhoneNav() => NavigationBar(
    key: const ValueKey('nav-inicio-telemovel'),
    height: 64,
    selectedIndex: 0,
    labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
    onDestinationSelected: (i) => onNav(
      const [
        HomeNav.home,
        HomeNav.live,
        HomeNav.movies,
        HomeNav.series,
        HomeNav.search,
      ][i],
    ),
    destinations: [
      NavigationDestination(
        icon: const Icon(Icons.home_outlined),
        selectedIcon: const Icon(Icons.home),
        label: tr('Início'),
      ),
      NavigationDestination(
        icon: const Icon(Icons.live_tv_outlined),
        label: tr('TV'),
      ),
      NavigationDestination(
        icon: const Icon(Icons.movie_outlined),
        label: tr('Filmes'),
      ),
      NavigationDestination(
        icon: const Icon(Icons.video_library_outlined),
        label: tr('Séries'),
      ),
      NavigationDestination(
        icon: const Icon(Icons.search),
        label: tr('Pesquisa'),
      ),
    ],
  );

  Widget homeScaffold(List<PlaylistEntry> visible) {
    final best = bestTiers(visible.map((e) => e.title));
    return Scaffold(
      bottomNavigationBar: MediaQuery.sizeOf(context).width < 600
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [const AudioMiniBar(), homePhoneNav()],
            )
          : const AudioMiniBar(),
      floatingActionButton: ListenableBuilder(
        listenable: homeScroll,
        builder: (context, _) =>
            homeScroll.hasClients && homeScroll.offset > 600
            ? FloatingActionButton.small(
                tooltip: tr('Voltar ao topo'),
                onPressed: () => homeScroll.animateTo(
                  0,
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeOutCubic,
                ),
                child: const Icon(Icons.keyboard_arrow_up),
              )
            : const SizedBox.shrink(),
      ),
      // A rolagem ocupa a largura toda (a roda funciona também nas margens
      // dos ecrãs largos); o conteúdo fica centrado até 1600 px.
      body: Center(
        child: LayoutBuilder(
          builder: (context, box) {
            final side = ((box.maxWidth - 1600) / 2).clamp(
              0.0,
              double.infinity,
            );
            return CustomScrollView(
              controller: homeScroll,
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: side),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      SliverPadding(
                        padding: homeSafePaddingOf(context),
                        sliver: SliverList.list(
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              child: header(context),
                            ),
                            if (privateMode) ...[
                              const SizedBox(height: 14),
                              const PrivateModeBanner(),
                            ],
                            const SizedBox(height: 22),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              child: hero(context),
                            ),
                            const SizedBox(height: 8),
                            ...rows(context),
                            if (entries.isNotEmpty) ...[
                              const SizedBox(height: 28),
                              Text(
                                key: m3uSection,
                                tr('A sua lista M3U'),
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                onChanged: (value) => setState(
                                  () => query = value.trim().toLowerCase(),
                                ),
                                decoration: InputDecoration(
                                  prefixIcon: Icon(Icons.search),
                                  hintText: tr('Pesquisar canais'),
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 8),
                              if (visible.isEmpty)
                                Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Center(
                                    child: Text(tr('Nenhum canal encontrado.')),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                      if (visible.isNotEmpty)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(48, 0, 48, 27),
                          sliver: SliverList.builder(
                            itemCount: visible.length,
                            itemBuilder: (context, index) {
                              final entry = visible[index];
                              return ListTile(
                                leading: ChannelLogo(url: entry.logo),
                                title: ChannelTitle(
                                  name: entry.title,
                                  best: best,
                                ),
                                trailing: const Icon(Icons.play_arrow),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => PlayerScreen.live(
                                      channels: visible,
                                      index: index,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Leitor no PC (teclado e rato): setas saltam 10 s em filmes e séries.
/// Pode ser forçado nos testes.
bool? desktopPlayerOverride;
bool get desktopPlayer =>
    desktopPlayerOverride ??
    (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.linux));

/// Volta do mini-leitor ao ecrã inteiro com o mesmo leitor (continua no
/// mesmo ponto, sem recarregar).
void reopenFloating(FloatingSession session, List<PlaylistEntry> episodes) {
  final taken = floatingPlayer.take();
  final navigator = appNavigator.currentState;
  if (taken == null || navigator == null) {
    taken?.player.dispose();
    return;
  }
  final url = session.entry.url;
  playerHandoff.request(url);
  playerHandoff.offer(url, (session.player, session.controller));
  final index = episodes.indexWhere((e) => e.url == url);
  unawaited(
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => index >= 0
            ? PlayerScreen.episodes(episodes: episodes, episodeIndex: index)
            : PlayerScreen(entry: session.entry),
      ),
    ),
  );
}

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.entry})
    : channels = const [],
      index = 0,
      live = false,
      epg = null,
      episodes = const [],
      episodeIndex = 0;

  /// Episódio de uma série: no fim, propõe o seguinte da lista.
  PlayerScreen.episodes({
    super.key,
    required this.episodes,
    required this.episodeIndex,
  }) : entry = episodes[episodeIndex],
       channels = const [],
       index = 0,
       live = false,
       epg = null;

  final List<PlaylistEntry> episodes;
  final int episodeIndex;

  /// Canal em direto com lista de canais: cima/baixo trocam de canal e o
  /// leitor religa sozinho quando a emissão cai.
  PlayerScreen.live({
    super.key,
    required this.channels,
    required this.index,
    this.epg,
  }) : entry = channels[index],
       live = true,
       episodes = const [],
       episodeIndex = 0;

  final PlaylistEntry entry;
  final List<PlaylistEntry> channels;
  final int index;
  final bool live;

  /// Guia do canal para o mini-guia "agora / a seguir" (opcional).
  final EpgLoader? epg;
  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  static const policy = ReconnectPolicy();

  /// Leitor vindo da pré-visualização (maximizar): continua sem recarregar.
  late final adopted = playerHandoff.take(widget.entry.url);
  late final player = adopted?.$1 ?? createPlayer(vod: !widget.live);
  late final controller = adopted?.$2 ?? VideoController(player);
  final subscriptions = <StreamSubscription<Object?>>[];
  late int index = widget.index;

  /// Lista de canais em uso (a lista rápida pode mudar de categoria).
  late List<PlaylistEntry> channels = widget.channels;
  late PlaylistEntry current = widget.entry;
  bool failed = false;
  bool reconnecting = false;
  bool showBanner = false;
  int attempts = 0;
  int generation = 0;
  Timer? retryTimer, bannerTimer, stallTimer, onlineTimer;
  final epgCache = EpgCache();
  List<EpgProgram> programs = const [];
  int? previousIndex;
  String typedNumber = '';
  Timer? numberTimer;
  bool showOptions = false;

  // --- Imagem sobre imagem (Android) ---
  bool inPip = false, pipSupported = false;

  // PC: mini-leitor sempre visível no canto do ecrã.
  bool inMini = false;

  void onMiniChanged() {
    if (!mounted) return;
    setState(() {
      inMini = miniWindow.active.value;
      if (inMini) {
        showOptions = false;
        showBanner = false;
      }
    });
    if (!inMini) refocusPlayer();
  }

  /// Troca o leitor pelo multiview (fecha esta ligação primeiro).
  void openMultiView() {
    final channels = this.channels, epg = widget.epg;
    final initial = [
      index,
      if (previousIndex != null && previousIndex != index) previousIndex!,
    ];
    unawaited(
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (context) => MultiViewScreen(
            channels: channels,
            initial: initial,
            maxConnections: xtreamMaxConnections,
            onFullScreen: (i) => unawaited(
              Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      PlayerScreen.live(channels: channels, index: i, epg: epg),
                ),
              ),
            ),
            onOtherMonitor: otherMonitorOpener(channels),
          ),
        ),
      ),
    );
  }

  void enterMini() {
    closeOptions();
    unawaited(miniWindow.enter());
  }

  void onPipChanged() {
    if (!mounted) return;
    setState(() {
      inPip = pictureInPicture.inPip.value;
      if (inPip) {
        showOptions = false;
        showBanner = false;
      }
    });
    if (!inPip) refocusPlayer();
  }

  /// Liga a entrada automática com a proporção do vídeo atual.
  void updatePip() {
    if (!pipSupported) return;
    unawaited(
      pictureInPicture.setAutoEnter(
        true,
        width: player.state.width ?? 16,
        height: player.state.height ?? 9,
      ),
    );
  }

  Future<void> setupPip() async {
    final ok = await pictureInPicture.isSupported();
    if (!mounted) return;
    setState(() => pipSupported = ok);
    updatePip();
  }

  void enterPip() {
    closeOptions();
    unawaited(pictureInPicture.enter());
  }

  /// Atraso da legenda em segundos (mpv `sub-delay`).
  double subDelay = 0;

  void setSubDelay(double seconds, {bool remember = true}) {
    setState(() => subDelay = seconds);
    final native = player.platform;
    if (native is NativePlayer) {
      unawaited(native.setProperty('sub-delay', seconds.toStringAsFixed(1)));
    }
    if (remember) {
      unawaited(playbackPrefs.setSubDelay(current, seconds, live: widget.live));
    }
  }

  // --- Gravar o canal em direto ---
  DownloadItem? get activeRecording {
    final now = DateTime.now();
    return downloads.recordingFor(current, now, now);
  }

  String? get activeRecordingLabel {
    final rec = activeRecording;
    if (rec == null) return null;
    final end = DateTime.fromMillisecondsSinceEpoch(rec.end!);
    final hh = end.hour.toString().padLeft(2, '0');
    final mm = end.minute.toString().padLeft(2, '0');
    return rec.state == DownloadState.running
        ? tr('A gravar até às {0}:{1}', [hh, mm])
        : tr('Gravação marcada até às {0}:{1}', [hh, mm]);
  }

  Future<void> toggleRecording() async {
    await downloads.load();
    final rec = activeRecording;
    if (rec != null) {
      await downloads.stopRecording(rec.key);
      closeOptions();
      notify(tr('Gravação parada. Está em Transferências.'));
      return;
    }
    final now = DateTime.now();
    final (onAir, _) = nowAndNext(programs, now);
    if (!mounted) return;
    final choice = await showDialog<Object>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(tr('Gravar {0}', [current.title])),
        children: [
          if (onAir != null)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, onAir),
              child: Text(
                tr('Até ao fim de "{0}" ({1})', [
                  onAir.title,
                  formatLocalTime(onAir.end),
                ]),
              ),
            ),
          for (final minutes in const [30, 60, 120])
            SimpleDialogOption(
              onPressed: () =>
                  Navigator.pop(context, Duration(minutes: minutes)),
              child: Text(
                minutes < 60 ? '$minutes minutos' : '${minutes ~/ 60} h',
              ),
            ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final end = choice is EpgProgram
        ? choice.end.add(const Duration(minutes: 3))
        : now.add(choice as Duration);
    final error = await downloads.addRecording(
      channel: current,
      start: now,
      end: end,
      programme: choice is EpgProgram ? choice.title : null,
    );
    if (!mounted) return;
    closeOptions();
    notify(
      error ??
          (xtreamMaxConnections == 1
              ? tr(
                  'A gravar. A conta só permite 1 ligação: se a imagem parar, deixe a gravar e veja mais tarde.',
                )
              : tr('A gravar. Fica em Transferências.')),
    );
  }

  // --- Continuar como estava: áudio, legendas e atraso por título ---
  bool restorePending = false;
  Uri? restoredFor;

  /// Repõe as escolhas assim que o leitor conhece as faixas do título.
  void maybeRestore() {
    if (!restorePending || !mounted) return;
    if (audioTracks.isEmpty && subtitleTracks.isEmpty) return;
    restorePending = false;
    restoredFor = current.url;
    unawaited(restorePrefs());
  }

  static List<(String?, String?)> _described(List<dynamic> tracks) => [
    for (final t in tracks) (t.language as String?, t.title as String?),
  ];

  Future<void> restorePrefs() async {
    await playbackPrefs.load();
    if (!mounted) return;
    final target = current;
    final saved = playbackPrefs.forTitle(target, live: widget.live);
    // Série: áudio e legendas como ficaram nos outros episódios.
    final series = seriesKey.isEmpty ? null : await seriesMemory.get(seriesKey);
    if (!mounted || !identical(current, target)) return;
    final audio = audioTracks, subtitles = subtitleTracks;
    final wantAudio =
        saved?.audio ??
        (series?.audio == null ? null : TrackChoice(language: series!.audio)) ??
        (playbackPrefs.audioLanguage == null
            ? null
            : TrackChoice(language: playbackPrefs.audioLanguage));
    if (wantAudio != null && audio.length > 1) {
      final i = matchTrack(_described(audio), wantAudio);
      if (i != null && audio[i].id != player.state.track.audio.id) {
        await player.setAudioTrack(audio[i]);
      }
    }
    if (!mounted || !identical(current, target)) return;
    final external = saved == null || widget.live
        ? null
        : await playbackPrefs.externalText(saved);
    if (!mounted || !identical(current, target)) return;
    if (external != null) {
      final cues = parseSubtitles(external);
      if (cues.isNotEmpty) {
        await loadSubtitle(
          SubtitleDocument(
            cues: cues,
            label: saved!.externalLabel ?? 'Legenda',
          ),
          remember: false,
        );
      }
    } else if (saved?.subtitlesOff ??
        (series?.text == 'off' ? true : null) ??
        (playbackPrefs.subtitlesOffByDefault &&
            player.state.track.subtitle.id != 'no')) {
      await player.setSubtitleTrack(SubtitleTrack.no());
    } else {
      final wantSub =
          saved?.subtitle ??
          (series?.text == null || series!.text == 'off'
              ? null
              : TrackChoice(language: series.text)) ??
          (playbackPrefs.subtitleLanguage == null
              ? null
              : TrackChoice(language: playbackPrefs.subtitleLanguage));
      if (wantSub != null && subtitles.isNotEmpty) {
        final i = matchTrack(_described(subtitles), wantSub);
        if (i != null && subtitles[i].id != player.state.track.subtitle.id) {
          await player.setSubtitleTrack(subtitles[i]);
        }
      }
    }
    if (!mounted || !identical(current, target)) return;
    final delay = saved?.subDelay ?? 0;
    if (delay != subDelay) {
      setSubDelay(delay, remember: false);
    } else {
      setState(() {});
    }
  }

  void notify(String text) => ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(tr(text))));

  /// Carrega uma legenda externa (ficheiro, online ou traduzida) e mostra-a.
  Future<void> loadSubtitle(
    SubtitleDocument doc, {
    bool remember = true,
    bool quiet = false,
  }) async {
    if (remember && !widget.live) {
      unawaited(
        playbackPrefs.setExternal(
          current,
          doc.toSrt(),
          doc.label,
          live: widget.live,
        ),
      );
    }
    // Ficheiro .srt próprio com caminho normal: no Windows o
    // SubtitleTrack.data do media_kit passava um endereço file:// que o mpv
    // abria como '' ("Can not open external file").
    final path = await writeSubtitleFile(doc.toSrt());
    await player.setSubtitleTrack(
      path == null
          ? SubtitleTrack.data(
              doc.toSrt(),
              title: doc.label,
              language: doc.language.isEmpty ? null : doc.language,
            )
          : SubtitleTrack.uri(
              path,
              title: doc.label,
              language: doc.language.isEmpty ? null : doc.language,
            ),
    );
    if (!mounted || quiet) return;
    setState(() => lastSubtitle = doc);
    notify(
      remember
          ? tr('Legenda "{0}" carregada ({1} falas).', [
              doc.label,
              doc.cues.length,
            ])
          : tr('Legenda "{0}" reposta.', [doc.label]),
    );
  }

  Future<void> importSubtitle() async {
    try {
      final doc = await pickSubtitleFile();
      if (doc != null) await loadSubtitle(doc);
    } on FormatException catch (e) {
      notify(e.message);
    } catch (_) {
      notify(tr('Não foi possível abrir o ficheiro.'));
    }
  }

  /// Última legenda externa carregada (a que se pode traduzir).
  SubtitleDocument? lastSubtitle;

  /// Tradução com IA a correr (a legenda vai mudando no vídeo).
  SubtitleTranslator? translating;
  int translateDone = 0, translateTotal = 0;

  /// Última vez que a tradução avançou (o indicador conta os segundos).
  DateTime translateMoved = DateTime.now();

  /// A legenda parcial da tradução está carregada no leitor (é trocada, não
  /// acumulada, a cada atualização).
  bool partialLoaded = false;
  Future<void>? partialJob;

  /// Como [dropPartial], sem esperar pela atualização em curso (é ela que
  /// chama).
  Future<void> dropPartial0() async {
    if (!partialLoaded) return;
    partialLoaded = false;
    final native = player.platform;
    if (native is NativePlayer) {
      try {
        await native.command(['sub-remove']);
      } catch (_) {}
    }
  }

  /// Tira do leitor a legenda parcial da tradução (a que está escolhida).
  Future<void> dropPartial() async {
    final pending = partialJob;
    if (pending != null) await pending.catchError((_) {});
    await dropPartial0();
  }

  Timer? translateTick;

  Future<void> translateSubtitle() async {
    final doc = lastSubtitle;
    if (doc == null) return;
    closeOptions();
    if (translating != null) {
      notify(tr('A legenda já está a ser traduzida.'));
      return;
    }
    final job = await showTranslateDialog(context, doc);
    refocusPlayer();
    if (job == null || !mounted) return;
    final key = TranslationCache.keyFor(doc, job.targetCode);
    final previous = await translationCache.load(key);
    if (!mounted) return;
    final translator = job.translator;
    translateMoved = DateTime.now();
    translateTick?.cancel();
    translateTick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    setState(() {
      translating = translator;
      translateTotal = doc.cues.length;
      translateDone = previous?.where((t) => t != null).length ?? 0;
    });
    var shown = DateTime.now();
    try {
      final result = await translator.translate(
        doc,
        target: job.target,
        targetCode: job.targetCode,
        previous: previous,
        onProgress: (done, _) {
          translateMoved = DateTime.now();
          if (mounted) setState(() => translateDone = done);
        },
        onPartial: (texts) {
          unawaited(translationCache.save(key, texts));
          // O que já está traduzido aparece logo no vídeo.
          final now = DateTime.now();
          if (mounted && now.difference(shown) > const Duration(seconds: 6)) {
            shown = now;
            final previous = partialJob;
            partialJob = () async {
              if (previous != null) await previous.catchError((_) {});
              await dropPartial0();
              if (!mounted) return;
              await loadSubtitle(
                applyTranslation(doc, texts, job.targetCode),
                remember: false,
                quiet: true,
              );
              partialLoaded = true;
            }();
            unawaited(partialJob);
          }
        },
      );
      await dropPartial();
      if (mounted) await loadSubtitle(result);
    } catch (e) {
      // Falhou ou foi cancelada: tira a parcial e volta à legenda original
      // (o que já foi traduzido fica guardado para continuar).
      await dropPartial();
      if (mounted) {
        for (final t in player.state.tracks.subtitle) {
          if (t.title == doc.label) {
            unawaited(player.setSubtitleTrack(t));
            break;
          }
        }
      }
      unawaited(
        errorLog.record(
          'Tradução ${translator.engine.name} (${translator.model}): $e',
          null,
          context: 'legendas',
        ),
      );
      if (mounted) {
        notify(
          '${SubtitleProviderException.describe(e)} '
          '${tr('O que já foi traduzido fica guardado: traduza de novo para continuar.')}',
        );
      }
    } finally {
      translateTick?.cancel();
      if (mounted) setState(() => translating = null);
    }
  }

  /// Indicador discreto no canto: progresso e cancelar.
  Widget translateBadge() {
    final total = translateTotal;
    final pct = total == 0 ? 0 : (translateDone * 100 / total).round();
    return Positioned(
      left: 24,
      top: 24,
      child: Material(
        key: const ValueKey('traducao-progresso'),
        color: Brand.bg.withAlpha(0xdd),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  value: total == 0 || translateDone == 0
                      ? null
                      : translateDone / total,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                tr('A traduzir legenda {0} % ({1} de {2})', [
                  pct,
                  translateDone,
                  total,
                ]),
              ),
              if (DateTime.now().difference(translateMoved).inSeconds >= 5)
                Text(
                  '  ${tr('a aguardar {0}: {1} s', [translating?.engine.name ?? '', DateTime.now().difference(translateMoved).inSeconds])}',
                  style: TextStyle(color: Brand.muted),
                ),
              IconButton(
                key: const ValueKey('traducao-cancelar'),
                tooltip: tr('Cancelar'),
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => translating?.cancel(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> searchSubtitle() async {
    closeOptions();
    // Procura exata como o VLsub do VLC: hash do ficheiro (2 pedidos
    // pequenos ao servidor, ou o ficheiro descarregado). Em contas de 1
    // ligação só com o ficheiro no aparelho, para não cortar a imagem.
    final local = downloads.localPathFor(current);
    final Future<String?>? hash = local != null
        ? osdbHashOfFile(local)
        : xtreamMaxConnections == 1 || current.url.scheme == 'file'
        ? (current.url.scheme == 'file'
              ? osdbHashOfFile(current.url.toFilePath())
              : null)
        : osdbHashOfUrl(playingUrl);
    final doc = await showSubtitleSearch(
      context,
      title: current.title,
      movieHash: hash,
    );
    if (doc != null && mounted) {
      try {
        await loadSubtitle(doc);
      } catch (e, stack) {
        unawaited(errorLog.record(e, stack, context: 'legendas'));
        notify(tr('Não foi possível juntar a legenda ao vídeo.'));
      }
    }
    refocusPlayer();
  }

  // --- Filmes e séries: continuar a ver e próximo episódio ---
  late int episode = widget.episodeIndex;
  DateTime lastSave = DateTime.fromMillisecondsSinceEpoch(0);
  Duration? resumedAt;
  Timer? resumedTimer, nextTimer, seekHintTimer;
  String? seekHint;
  int? nextCountdown;

  bool get hasNextEpisode =>
      widget.episodes.isNotEmpty && episode + 1 < widget.episodes.length;

  // --- Memória da série: genérico, áudio e legendas; "Ainda está a ver?" ---
  late final String seriesKey = widget.episodes.length > 1
      ? seriesKeyFor(widget.episodes)
      : '';
  IntroSpan? intro;
  bool skipVisible = false;
  Duration? skipFrom, skipTo;
  Timer? skipLearnTimer;

  /// Episódios seguidos que começaram sozinhos (sem tocar no comando).
  int autoRuns = 0;
  bool askStill = false;

  void loadSeriesMemory() {
    if (seriesKey.isEmpty) return;
    unawaited(
      seriesMemory.get(seriesKey).then((m) {
        if (mounted) setState(() => intro = m.intro);
      }),
    );
  }

  void onSeriesPosition(Duration position) {
    final show = offerSkip(intro, position) && !askStill;
    if (show != skipVisible && mounted) setState(() => skipVisible = show);
  }

  void skipIntro() {
    final to = intro?.to;
    if (to == null) return;
    unawaited(player.seek(to));
    setState(() => skipVisible = false);
  }

  /// Saltos para a frente seguidos no início do episódio = genérico.
  void learnFromSeek(Duration from, Duration to) {
    if (seriesKey.isEmpty) return;
    if (to <= from) {
      skipLearnTimer?.cancel();
      skipFrom = null;
      return;
    }
    skipFrom ??= from;
    skipTo = to;
    skipLearnTimer?.cancel();
    skipLearnTimer = Timer(const Duration(seconds: 3), () {
      final a = skipFrom, b = skipTo;
      skipFrom = null;
      if (a == null || b == null) return;
      final learned = learnIntro(intro, a, b);
      if (learned == null) return;
      intro = learned;
      unawaited(
        seriesMemory.update(seriesKey, (m) => m.copyWith(intro: learned)),
      );
    });
  }

  bool onAnyKey(KeyEvent event) {
    if (event is KeyDownEvent) autoRuns = 0;
    return false;
  }

  void keepWatching() {
    autoRuns = 0;
    setState(() => askStill = false);
    playNextEpisode();
  }

  void saveProgress({bool force = false}) {
    // Programas vistos de novo não entram em "Continuar a ver".
    if (widget.live || isCatchupUrl(current.url)) return;
    final now = DateTime.now();
    if (!force && now.difference(lastSave) < const Duration(seconds: 10)) {
      return;
    }
    final duration = player.state.duration;
    if (duration <= Duration.zero) return;
    lastSave = now;
    unawaited(watchProgress.record(current, player.state.position, duration));
  }

  void onVodFinished() {
    final duration = player.state.duration;
    unawaited(watchProgress.record(current, duration, duration));
    if (!hasNextEpisode || nextCountdown != null) return;
    setState(() => nextCountdown = 10);
    nextTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      final left = (nextCountdown ?? 0) - 1;
      if (left <= 0) {
        // 3.º episódio seguido sem tocar no comando: pergunta primeiro.
        if (++autoRuns >= 3) {
          timer.cancel();
          setState(() {
            nextCountdown = null;
            askStill = true;
          });
          return;
        }
        playNextEpisode();
      } else {
        setState(() => nextCountdown = left);
      }
    });
  }

  void cancelNext() {
    nextTimer?.cancel();
    setState(() => nextCountdown = null);
    refocusPlayer();
  }

  void playNextEpisode() {
    nextTimer?.cancel();
    if (!hasNextEpisode) return;
    setState(() {
      nextCountdown = null;
      episode++;
      current = widget.episodes[episode];
      failed = false;
    });
    refocusPlayer();
    openCurrent();
  }

  /// Tecla Guia: grelha EPG aberta no canal que se está a ver; escolher um
  /// programa a dar muda para esse canal aqui mesmo.
  Future<void> openGuide() async {
    final guide = currentGuideContext;
    if (guide == null) return;
    final list = hasChannels ? this.channels : [current];
    final (channels, positions) = guide.channelsFor(list);
    if (channels.isEmpty) return;
    final at = positions.indexOf(hasChannels ? index : 0);
    final picked = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => EpgGridScreen(
          channels: channels,
          load: guide.load,
          initialIndex: at < 0 ? 0 : at,
          canReplay: guide.canReplay,
          onReplay: guide.onReplay,
          onPlay: (gridContext, row) =>
              Navigator.of(gridContext).pop(positions[row]),
        ),
      ),
    );
    if (!mounted) return;
    refocusPlayer();
    if (picked != null && hasChannels && picked != index) goTo(picked);
  }

  /// A tocar a partir da fonte de reserva do operador.
  bool onBackup = false;

  /// O que o leitor abre: o ficheiro descarregado (filmes/episódios, sem
  /// internet) ou o endereço do fornecedor.
  String get mediaSource {
    if (!widget.live) {
      final local = downloads.localPathFor(current);
      if (local != null) return local;
    }
    final url = playingUrl;
    return url.scheme == 'file' ? url.toFilePath() : url.toString();
  }

  /// A tocar a partir do aparelho (não usa a ligação ao fornecedor).
  bool get playingLocal =>
      current.url.scheme == 'file' ||
      (!widget.live && downloads.localPathFor(current) != null);

  Uri get playingUrl =>
      (onBackup ? backupSources.backupFor(current) : null) ?? playing.url;

  /// Versão do canal a tocar (outra qualidade do mesmo canal na lista);
  /// `null` = a que foi escolhida.
  PlaylistEntry? version;
  PlaylistEntry get playing => version ?? current;

  String get versionLabel {
    final tier = tierOf(playing.title)?.label;
    if (steppedDown) {
      return tier == null
          ? 'Qualidade reduzida (rede fraca)'
          : '$tier   rede fraca';
    }
    return tier == null ? 'Melhor versão' : tr('Melhor versão: {0}', [tier]);
  }

  /// Desceu de qualidade porque a rede não aguentou.
  bool steppedDown = false;

  /// Paragens a carregar no último minuto (rede abaixo do débito do canal).
  final bufferHits = <DateTime>[];

  /// Escolhe a versão do canal conforme Definições > Qualidade.
  void chooseVersion() {
    steppedDown = false;
    weakNetwork = false;
    bufferHits.clear();
    if (!widget.live) return;
    final best = pickVersion(current, channels, qualityPrefs.mode);
    version = best.url == current.url ? null : best;
  }

  /// Passa para a versão pior seguinte; false se já está na mais leve.
  bool stepDown() {
    if (!widget.live || onBackup) return false;
    if (qualityPrefs.mode == QualityMode.chosen) return false;
    final lower = lowerVersion(playing, current, channels);
    if (lower == null) return false;
    setState(() {
      version = lower;
      steppedDown = true;
      attempts = 0;
      reconnecting = true;
    });
    bufferHits.clear();
    openCurrent();
    return true;
  }

  /// Direto: 3 paragens a carregar num minuto = rede não chega; desce.
  void countBuffering() {
    if (!widget.live || zapWatch != null || failed || casting != null) return;
    final now = DateTime.now();
    // O arranque de um canal também "carrega": não conta como rede fraca.
    final opened = openedAt;
    if (opened != null && now.difference(opened) < const Duration(seconds: 8)) {
      return;
    }
    bufferHits
      ..add(now)
      ..removeWhere((t) => now.difference(t) > const Duration(minutes: 1));
    if (bufferHits.length >= 3 && !stepDown()) {
      // Já na versão mais leve: avisa que a rede não chega para o canal.
      if (!weakNetwork && mounted) setState(() => weakNetwork = true);
    }
  }

  // --- Baixa latência (Definições > Qualidade de vídeo) ---
  Timer? latencyTimer;
  double playbackRate = 1.0;
  DateTime? lastJump;
  int farChecks = 0;

  /// Quando o vídeo atual foi aberto (ignorar o arranque nas medições).
  DateTime? openedAt;

  /// Direto em baixa latência: a cada segundo vê quanto vídeo está em
  /// reserva; acelera 5% até voltar a ~3 s ou salta para o direto.
  void watchLatency() {
    latencyTimer?.cancel();
    if (!widget.live || !qualityPrefs.watchesLatency) return;
    latencyTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(tuneLatency()),
    );
  }

  DateTime? lastStallAt;

  Future<void> tuneLatency() async {
    if (!mounted || casting != null || failed || zapWatch != null) return;
    // Logo após abrir, o servidor manda um bloco de vídeo de uma vez: a
    // reserva parece grande mas desce sozinha. Espera antes de decidir.
    final opened = openedAt;
    if (opened != null &&
        DateTime.now().difference(opened) < const Duration(seconds: 10)) {
      return;
    }
    if (player.state.buffering) lastStallAt = DateTime.now();
    if (!player.state.playing || player.state.buffering) return;
    final auto = !qualityPrefs.lowLatency;
    // Automático: depois de uma paragem a rede está fraca; não gasta a
    // reserva a acelerar durante 30 s.
    final stall = lastStallAt;
    if (auto &&
        stall != null &&
        DateTime.now().difference(stall) < const Duration(seconds: 30)) {
      if (playbackRate != 1.0) {
        playbackRate = 1.0;
        unawaited(player.setRate(1.0));
      }
      return;
    }
    final native = player.platform;
    if (native is! NativePlayer) return;
    double? ahead;
    try {
      ahead = double.tryParse(
        await native.getProperty('demuxer-cache-duration'),
      );
    } catch (_) {
      return;
    }
    if (ahead == null || !mounted) return;
    final step = latencyStep(ahead, playbackRate, auto: auto);
    if (step.jump) {
      // Só salta se continuar longe do direto 5 s seguidos.
      if (++farChecks < 5) return;
      farChecks = 0;
      final now = DateTime.now();
      final last = lastJump;
      if (last == null || now.difference(last) > const Duration(minutes: 1)) {
        lastJump = now;
        goLive();
      }
      return;
    }
    farChecks = 0;
    if (step.rate != playbackRate) {
      playbackRate = step.rate;
      unawaited(player.setRate(step.rate));
    }
  }

  /// "Ir para o direto": volta a ligar e começa no ponto mais recente.
  void goLive() {
    if (!widget.live) return;
    if (showOptions) closeOptions();
    startZap();
    openCurrent();
  }

  /// Paragens seguidas sem versão mais leve para onde descer.
  bool weakNetwork = false;

  /// Mede pedido de canal → imagem a correr (diagnóstico de zapping).
  Stopwatch? zapWatch;

  void startZap() {
    zapWatch = Stopwatch()..start();
    zapLoaded = false;
  }

  /// O vídeo novo já passou por "a carregar": antes disso o estado
  /// "a tocar" ainda é do vídeo anterior (dava 1.ª imagem irreal, ~90 ms).
  bool zapLoaded = false;

  /// Pedido → primeira imagem do vídeo atual (estatísticas).
  Duration? firstFrame;
  bool showStats = false;

  void maybeRecordZap() {
    final watch = zapWatch;
    if (watch == null || !zapLoaded) return;
    zapWatch = null;
    firstFrame = watch.elapsed;
    if (widget.live) {
      zapStats.record(current.title, watch.elapsed);
      usageStats.zap(watch.elapsed);
    }
    if (showStats && mounted) setState(() {});
  }

  /// Resultado da verificação de internet quando a reprodução desiste.
  bool? offline;

  /// Sem internet: verifica a cada 5 s e retoma sozinho quando voltar.
  void waitForInternet(PlaylistEntry target) {
    onlineTimer?.cancel();
    onlineTimer = Timer.periodic(const Duration(seconds: 5), (timer) async {
      final ok = await internetAvailable(target.url);
      if (!mounted || !failed || !identical(current, target)) {
        timer.cancel();
        return;
      }
      if (ok) {
        timer.cancel();
        retry();
      }
    });
  }

  void checkConnection() {
    offline = null;
    final target = current;
    internetAvailable(target.url).then((ok) {
      if (mounted && failed && identical(current, target)) {
        setState(() => offline = !ok);
        if (!ok) waitForInternet(target);
      }
    });
  }

  AspectMode aspect = AspectMode.fit;
  final keysFocus = FocusNode(debugLabel: 'leitor');

  /// Proporção guardada para o canal atual (padrão: Ajustar).
  void loadAspect() {
    final target = current;
    aspect = AspectMode.fromName(channelLibrary.aspectFor(target));
    channelLibrary.load().then((_) {
      if (mounted && identical(current, target)) {
        setState(
          () => aspect = AspectMode.fromName(channelLibrary.aspectFor(target)),
        );
      }
    });
  }

  static bool _realTrack(String id) => id != 'auto' && id != 'no';

  List<AudioTrack> get audioTracks => [
    for (final t in player.state.tracks.audio)
      if (_realTrack(t.id)) t,
  ];

  List<SubtitleTrack> get subtitleTracks => [
    for (final t in player.state.tracks.subtitle)
      if (_realTrack(t.id)) t,
  ];

  /// Toque simples: em direto mostra o mini-guia; em VOD pausa/retoma.
  /// Clique/toque no canal: mostra o programa atual e o seguinte (e
  /// esconde-os num segundo clique).
  void onTouchTap() {
    if (widget.live) {
      if (showBanner) {
        bannerTimer?.cancel();
        setState(() => showBanner = false);
        return;
      }
      setState(() => flashBanner(const Duration(seconds: 6)));
    } else {
      unawaited(player.playOrPause());
    }
  }

  /// Toque duplo: em VOD salta 10 s (lado direito avança, esquerdo recua);
  /// em direto pausa/retoma.
  void onTouchDoubleTap(bool rightSide) {
    // PC: duplo clique alterna ecrã inteiro / janela (como noutros leitores).
    if (desktopFullScreen.enabled) {
      unawaited(desktopFullScreen.toggle());
      return;
    }
    if (widget.live) {
      unawaited(player.playOrPause());
      return;
    }
    seekBy(Duration(seconds: rightSide ? 10 : -10));
  }

  /// Deslize: cima/baixo troca de canal; esquerda/direita salta 10 s em VOD.
  void onTouchSwipe(SwipeDirection direction) {
    switch (direction) {
      case SwipeDirection.up:
        if (hasChannels) switchChannel(1);
      case SwipeDirection.down:
        if (hasChannels) switchChannel(-1);
      // Em direto recua/avança dentro do que a app já guardou.
      case SwipeDirection.left:
        seekBy(const Duration(seconds: -10));
      case SwipeDirection.right:
        seekBy(const Duration(seconds: 10));
    }
  }

  void seekBy(Duration step) {
    final duration = player.state.duration;
    final from = player.state.position;
    var target = from + step;
    if (target < Duration.zero) target = Duration.zero;
    if (duration > Duration.zero && target > duration) target = duration;
    learnFromSeek(from, target);
    unawaited(player.seek(target));
    seekHintTimer?.cancel();
    setState(() => seekHint = step.isNegative ? '−10 s' : '+10 s');
    seekHintTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => seekHint = null);
    });
  }

  void showHint(String text) {
    seekHintTimer?.cancel();
    setState(() => seekHint = text);
    seekHintTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => seekHint = null);
    });
  }

  /// Roda do rato: volume; com Ctrl troca de canal (direto) ou salta 10 s
  /// (filmes e séries).
  void onWheel(double dy, bool ctrl) {
    final up = dy < 0;
    if (ctrl) {
      if (widget.live) {
        if (hasChannels) switchChannel(up ? -1 : 1);
      } else {
        seekBy(Duration(seconds: up ? 10 : -10));
      }
      return;
    }
    final volume = (player.state.volume + (up ? 5 : -5)).clamp(0.0, 100.0);
    unawaited(player.setVolume(volume));
    unawaited(playbackPrefs.setVolume(volume));
    showHint(volume == 0 ? 'Sem som' : 'Volume ${volume.round()} %');
  }

  /// Parte do painel aberta pelos botões Áudio/Legendas (null = tudo).
  OptionsSection? optionsOnly;

  void openOptions([OptionsSection? only]) => setState(() {
    optionsOnly = only;
    showOptions = true;
    showBanner = false;
  });

  void closeOptions() {
    setState(() => showOptions = false);
    refocusPlayer();
  }

  /// Devolve o comando ao leitor depois de fechar um painel ou o cartão.
  void refocusPlayer() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !showOptions) keysFocus.requestFocus();
    });
  }

  Widget optionsPanel() {
    final audio = audioTracks, subtitles = subtitleTracks;
    final track = player.state.track;
    return PlayerOptionsPanel(
      only: optionsOnly,
      audio: [
        for (var i = 0; i < audio.length; i++)
          trackLabel(audio[i].title, audio[i].language, i),
      ],
      audioSelected: audio.indexWhere((t) => t.id == track.audio.id),
      onAudio: (i) async {
        await player.setAudioTrack(audio[i]);
        final lang = audio[i].language;
        if (seriesKey.isNotEmpty && lang != null && lang.isNotEmpty) {
          unawaited(
            seriesMemory.update(seriesKey, (m) => m.copyWith(audio: lang)),
          );
        }
        unawaited(
          playbackPrefs.setAudio(
            current,
            TrackChoice(
              language: audio[i].language,
              title: audio[i].title,
              index: i,
            ),
            live: widget.live,
          ),
        );
        if (mounted) setState(() {});
      },
      subtitles: [
        for (var i = 0; i < subtitles.length; i++)
          trackLabel(subtitles[i].title, subtitles[i].language, i),
      ],
      // Legendas externas aparecem na lista do mpv com o seu nome.
      subtitleSelected: track.subtitle.data || track.subtitle.uri
          ? subtitles.lastIndexWhere((t) => t.title == track.subtitle.title)
          : subtitles.indexWhere((t) => t.id == track.subtitle.id),
      // Legendas externas só fazem sentido em filmes e séries.
      onImportSubtitle: widget.live ? null : importSubtitle,
      onSearchSubtitle: widget.live ? null : searchSubtitle,
      onTranslateSubtitle: widget.live || lastSubtitle == null
          ? null
          : translateSubtitle,
      subtitleDelay: subDelay,
      onSubtitleDelay: setSubDelay,
      onOtherMonitor: widget.live && hasChannels && MiniWindow.isDesktopWindow
          ? () {
              closeOptions();
              unawaited(openChannelWindow(channels, index));
            }
          : null,
      onMultiView: widget.live && channels.length > 1 ? openMultiView : null,
      onPictureInPicture: pipSupported
          ? enterPip
          : (miniWindow.enabled ? enterMini : null),
      onSound: () {
        closeOptions();
        unawaited(showSoundSheet(context));
      },
      onCast: () => unawaited(startCast()),
      onGoLive: widget.live && casting == null ? goLive : null,
      onRecord: widget.live && !playingLocal
          ? () => unawaited(toggleRecording())
          : null,
      recordingLabel: activeRecordingLabel,
      castingTo: casting?.name,
      onStopCast: casting != null ? () => unawaited(stopCast()) : null,
      onStats: () => setState(() {
        showStats = !showStats;
        showOptions = false;
      }),
      pipTitle: pipSupported ? 'Imagem sobre imagem' : 'Mini-leitor',
      pipHint: pipSupported
          ? tr('Também entra sozinho ao sair da app')
          : tr('Janela pequena sempre visível; duplo clique volta'),
      onSubtitle: (i) async {
        await player.setSubtitleTrack(
          i < 0 ? SubtitleTrack.no() : subtitles[i],
        );
        final subLang = i < 0 ? 'off' : subtitles[i].language;
        if (seriesKey.isNotEmpty && subLang != null && subLang.isNotEmpty) {
          unawaited(
            seriesMemory.update(seriesKey, (m) => m.copyWith(text: subLang)),
          );
        }
        // Escolher de novo a legenda externa já carregada: fica como está.
        final isExternal =
            i >= 0 &&
            lastSubtitle != null &&
            subtitles[i].title == lastSubtitle!.label;
        if (!isExternal) {
          unawaited(
            playbackPrefs.setSubtitle(
              current,
              i < 0
                  ? null
                  : TrackChoice(
                      language: subtitles[i].language,
                      title: subtitles[i].title,
                      index: i,
                    ),
              live: widget.live,
            ),
          );
        }
        if (mounted) setState(() {});
      },
      aspect: aspect,
      onAspect: (mode) {
        setState(() => aspect = mode);
        unawaited(
          channelLibrary.setAspect(
            current,
            mode == AspectMode.fit ? null : mode.name,
          ),
        );
      },
      isFavorite: widget.live ? channelLibrary.isFavorite(current) : null,
      onFavorite: widget.live
          ? () async {
              await channelLibrary.toggleFavorite(current);
              if (mounted) setState(() {});
            }
          : null,
      onClose: closeOptions,
    );
  }

  /// Guarda o canal nos recentes (alimenta "Recentes" e "Continuar").
  void remember() {
    if (widget.live) unawaited(channelLibrary.addRecent(current));
  }

  /// Teclas numéricas: muda para o canal marcado 2 s após o último número.
  void onDigit(int digit) {
    if (!hasChannels) return;
    numberTimer?.cancel();
    setState(() {
      typedNumber = '$typedNumber$digit';
      if (typedNumber.length > 4) typedNumber = typedNumber.substring(1);
    });
    numberTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      final target = channelForNumber(typedNumber, channels.length);
      setState(() => typedNumber = '');
      if (target != null && target != index) goTo(target);
    });
  }

  bool get hasChannels => channels.length > 1;

  /// Pede o guia em segundo plano; nunca atrasa nem bloqueia a imagem.
  void loadEpg() {
    final loader = widget.epg;
    if (loader == null) return;
    final target = current;
    final now = DateTime.now();
    final cached = epgCache.peek(target, now);
    if (cached != null) {
      programs = cached;
      return;
    }
    programs = const [];
    epgCache
        .get(target, loader, now)
        .then((list) {
          if (mounted && identical(current, target)) {
            setState(() => programs = list);
          }
        })
        .catchError((Object _) {
          // Sem guia: o mini-guia mostra só o nome do canal.
        });
  }

  /// OK: primeiro mostra o mini-guia; com o mini-guia visível, pausa/retoma.
  void onOk() {
    if (failed) {
      retry();
    } else if (showBanner) {
      unawaited(player.playOrPause());
    } else {
      setState(() => flashBanner(const Duration(seconds: 5)));
    }
  }

  /// Mini-leitor dentro da app ao sair com Voltar (PC e telemóvel; na
  /// box de TV não há rato nem toque para o usar).
  bool floatAllowed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    floatAllowed =
        MiniWindow.isDesktopWindow ||
        MediaQuery.sizeOf(context).shortestSide < 600;
  }

  /// Box de TV (ecrã de 540 dp também conta como "pequeno"): só com toque.
  bool get floatNow =>
      MiniWindow.isDesktopWindow ||
      (floatAllowed &&
          FocusManager.instance.highlightMode == FocusHighlightMode.touch);

  @override
  void initState() {
    super.initState();
    // Outro vídeo a abrir: o mini-leitor anterior fecha.
    if (adopted == null) floatingPlayer.close();
    // Pré-visualização de outro vídeo entregue e não levada: fecha.
    if (adopted == null) playerHandoff.clear();
    playerGate.opened();
    pictureInPicture.inPip.addListener(onPipChanged);
    miniWindow.active.addListener(onMiniChanged);
    unawaited(setupPip());
    // PC: "Ecrã inteiro" é mesmo o ecrã todo, não só a janela da app.
    unawaited(desktopFullScreen.hold());
    // Telemóvel: sem barras do sistema e na horizontal.
    unawaited(mobileFullScreen.hold());
    // Conta de 1 ligação: as transferências esperam enquanto se vê.
    holdsDownloads = !playingLocal && xtreamMaxConnections == 1;
    if (holdsDownloads) downloads.suspend();
    wakeTopBar();
    watchLatency();
    subscriptions
      ..add(player.stream.error.listen(onPlayerError))
      ..add(player.stream.width.listen((_) => updatePip()))
      ..add(
        player.stream.playing.listen((playing) {
          if (playing && !player.state.buffering) maybeRecordZap();
        }),
      )
      ..add(
        player.stream.completed.listen((done) {
          // Num canal em direto, "terminou" significa que a emissão caiu.
          if (done && widget.live) onDrop();
          if (done && !widget.live) onVodFinished();
        }),
      )
      ..add(
        player.stream.buffering.listen((buffering) {
          watchStall(buffering);
          if (buffering && player.state.playing) countBuffering();
          if (buffering && zapWatch != null) zapLoaded = true;
          if (!buffering && player.state.playing && mounted) {
            maybeRecordZap();
            if (attempts > 0 || reconnecting) {
              setState(() {
                attempts = 0;
                reconnecting = false;
              });
            }
          }
        }),
      );
    if (!widget.live) {
      subscriptions.add(player.stream.position.listen((_) => saveProgress()));
      if (seriesKey.isNotEmpty) {
        loadSeriesMemory();
        subscriptions.add(player.stream.position.listen(onSeriesPosition));
        HardwareKeyboard.instance.addHandler(onAnyKey);
      }
    } else {
      unawaited(loadBackupSources());
    }
    // Áudio, legendas e volume como ficaram da última vez.
    restorePending = true;
    subscriptions.add(player.stream.tracks.listen((_) => maybeRestore()));
    unawaited(
      playbackPrefs.load().then((_) {
        final volume = playbackPrefs.volume;
        if (mounted && volume != null && player.state.volume != volume) {
          unawaited(player.setVolume(volume));
        }
        maybeRestore();
      }),
    );
    // Do leitor adotado não há 1.ª imagem a medir (já estava a tocar).
    if (adopted == null) startZap();
    chooseVersion();
    if (adopted != null && version == null) {
      // Já está a tocar (veio da pré-visualização): não volta a abrir.
      generation++;
    } else if (widget.live) {
      openCurrent();
    } else {
      // Lê primeiro onde ficou, para abrir já na posição certa.
      watchProgress.load().whenComplete(() {
        if (mounted) openCurrent();
      });
    }
    remember();
    loadAspect();
    if (hasChannels || widget.epg != null) flashBanner();
  }

  // --- Enviar para a TV (DLNA / Chromecast) ---

  /// TV para onde o vídeo foi enviado (null = toca aqui).
  CastTarget? casting;
  bool castBusy = false;
  String? castError;

  Future<void> startCast() async {
    closeOptions();
    final target = await pickCastTarget(context);
    if (target == null || !mounted) return;
    final previous = casting;
    if (previous != null && previous.id != target.id) {
      unawaited(previous.stop().catchError((Object _) {}));
    }
    casting = target;
    await sendToTv();
  }

  /// Manda o canal/filme atual para a TV e liberta o leitor daqui (muitas
  /// contas só aceitam uma ligação de cada vez).
  Future<void> sendToTv() async {
    final target = casting;
    if (target == null) return;
    generation++; // Erros/fim do leitor local deixam de contar.
    retryTimer?.cancel();
    stallTimer?.cancel();
    setState(() {
      castBusy = true;
      castError = null;
      failed = false;
      reconnecting = false;
      showOptions = false;
    });
    // Muitas contas só aceitam uma ligação: fecha a daqui e dá tempo ao
    // servidor para a libertar antes de a TV pedir o vídeo.
    try {
      await player.stop();
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    if (!mounted || !identical(casting, target)) return;
    String? error;
    try {
      await target.play(playingUrl, title: current.title, live: widget.live);
    } on CastException catch (e) {
      error = e.message;
    } catch (_) {
      error = tr('Não foi possível enviar para a TV.');
    }
    if (!mounted || !identical(casting, target)) return;
    setState(() {
      castBusy = false;
      castError = error;
    });
    refocusPlayer();
  }

  /// Volta a ver aqui; [stopTv] também pára a TV.
  Future<void> stopCast({bool stopTv = true}) async {
    final target = casting;
    setState(() {
      casting = null;
      castBusy = false;
      castError = null;
      showOptions = false;
    });
    if (stopTv && target != null) {
      unawaited(target.stop().catchError((Object _) {}));
    }
    refocusPlayer();
    startZap();
    openCurrent();
  }

  Widget castOverlay() {
    final target = casting!;
    final theme = Theme.of(context);
    return Positioned.fill(
      child: ColoredBox(
        key: const ValueKey('a-ver-na-tv'),
        color: const Color(0xF2080B12),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  castError != null ? Icons.cast_connected : Icons.cast,
                  size: 64,
                  color: castError != null
                      ? theme.colorScheme.error
                      : Brand.accent,
                ),
                const SizedBox(height: 16),
                Text(
                  castBusy
                      ? tr('A enviar para {0}…', [target.name])
                      : castError ?? tr('A ver na TV: {0}', [target.name]),
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  castError == null
                      ? current.title
                      : tr('Confirma que a TV está ligada e na mesma rede.'),
                  style: theme.textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
                if (widget.live && hasChannels && castError == null) ...[
                  const SizedBox(height: 8),
                  Text(
                    tr('Cima/baixo troca o canal na TV.'),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 24),
                if (castBusy)
                  const CircularProgressIndicator()
                else
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    alignment: WrapAlignment.center,
                    children: [
                      if (castError != null)
                        FilledButton.icon(
                          key: const ValueKey('tv-tentar'),
                          onPressed: () => unawaited(sendToTv()),
                          icon: const Icon(Icons.refresh),
                          label: Text(tr('Tentar outra vez')),
                        ),
                      FilledButton.tonalIcon(
                        key: const ValueKey('tv-ver-aqui'),
                        onPressed: () => unawaited(stopCast()),
                        icon: const Icon(Icons.devices),
                        label: Text(tr('Ver aqui')),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('tv-outra'),
                        onPressed: () => unawaited(startCast()),
                        icon: const Icon(Icons.cast),
                        label: Text(tr('Outra TV')),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void openCurrent({Duration? at}) {
    if (casting != null) {
      unawaited(sendToTv());
      return;
    }
    openedAt = DateTime.now();
    watchingSince ??= openedAt;
    farChecks = 0;
    if (playbackRate != 1.0) {
      playbackRate = 1.0;
      unawaited(player.setRate(1.0));
    }
    final mine = ++generation;
    stallTimer?.cancel();
    // Mesmo título a religar: mantém o que está; título novo: repõe o seu.
    if (restoredFor != current.url) restorePending = true;
    final resume = widget.live ? null : at ?? watchProgress.resumeAt(current);
    if (resume != null) {
      resumedAt = resume;
      resumedTimer?.cancel();
      resumedTimer = Timer(const Duration(seconds: 5), () {
        if (mounted) setState(() => resumedAt = null);
      });
    }
    unawaited(
      applyLocalSubtitles()
          .then((_) => player.open(Media(mediaSource, start: resume)))
          .catchError((Object _) {
            if (mine == generation) onDrop();
          }),
    );
  }

  /// Conteúdo local: as legendas ao lado do vídeo (mesmo nome, pasta Subs)
  /// entram como faixas; o mpv escolhe pela língua da app.
  Future<void> applyLocalSubtitles() async {
    final native = player.platform;
    if (native is! NativePlayer || widget.live) return;
    final path = current.url.scheme == 'file' ? current.url.toFilePath() : null;
    final separator = Platform.isWindows ? ';' : ':';
    // Línguas preferidas primeiro; no máximo 12 ficheiros (as pastas Subs
    // das "releases" trazem 30+ e cada uma atrasa a abertura). `.sub` sem
    // o `.idx` não abre e dava erro no leitor.
    final preferred = appLanguage.value == 'en'
        ? const ['en']
        : const ['pt', 'pt-BR', 'en'];
    int rank(LocalSubtitle s) {
      final i = preferred.indexOf(s.language ?? '');
      return i < 0 ? preferred.length : i;
    }

    final candidates = [
      if (path != null)
        for (final s in localLibrary.subtitlesFor(path))
          if (!s.path.contains(separator) &&
              !s.path.toLowerCase().endsWith('.sub'))
            s,
    ]..sort((a, b) => rank(a).compareTo(rank(b)));
    final subs = [for (final s in candidates.take(12)) s.path];
    try {
      // Ficheiro no disco: não precisa de 10 min de memória à frente (num
      // disco USB lento isso só gasta leitura); filmes da internet sim.
      final local = path != null;
      await native.setProperty('demuxer-readahead-secs', local ? '60' : '600');
      await native.setProperty('cache-secs', local ? '60' : '600');
      await native.setProperty('cache-pause-wait', local ? '1' : '3');
      await native.setProperty('sub-auto', subs.isEmpty ? 'exact' : 'no');
      // Lista vazia: limpar com change-list. Pôr '' deixava uma entrada
      // vazia e o mpv tentava abrir '' em cada filme ("Can not open external
      // file", visto no registo do PC).
      if (subs.isEmpty) {
        await native.command(['change-list', 'sub-files', 'clr', '']);
      } else {
        await native.setProperty('sub-files', subs.join(separator));
      }
      if (subs.isNotEmpty) {
        await native.setProperty(
          'slang',
          appLanguage.value == 'en'
              ? 'en,eng'
              : 'pt,por,pt-PT,pob,pt-BR,en,eng',
        );
      }
    } catch (_) {
      // mpv sem estas opções: toca sem as legendas externas.
    }
  }

  /// O mpv avisa de muitos erros que não param o vídeo (legenda que não
  /// abre, faixa de áudio rara, capa dentro do MKV). Em filmes, séries e
  /// conteúdo local só volta a abrir se o vídeo não arrancou ou parou de
  /// andar; antes, cada aviso recomeçava o vídeo.
  void onPlayerError(String message) {
    unawaited(
      errorLog.record(
        'Leitor: $message',
        null,
        context: widget.live
            ? 'direto'
            : playingLocal
            ? 'local'
            : 'filme/série',
      ),
    );
    if (widget.live) {
      onDrop();
      return;
    }
    final mine = generation;
    final before = player.state.position;
    Timer(const Duration(seconds: 3), () {
      if (!mounted || mine != generation || failed) return;
      final opened = player.state.duration > Duration.zero;
      final moving = player.state.position != before;
      if (!opened || (player.state.playing && !moving)) onDrop();
    });
  }

  /// Vídeo parado a carregar demasiado tempo sem erro: volta a ligar.
  void watchStall(bool buffering) {
    stallTimer?.cancel();
    if (casting != null) return;
    if (!buffering || failed) return;
    final mine = generation;
    stallTimer = Timer(stallLimit(live: widget.live), () {
      if (!mounted || mine != generation || failed) return;
      if (player.state.buffering && player.state.playing) onDrop();
    });
  }

  void onDrop() {
    if (!mounted || casting != null) return;
    zapWatch = null; // Falhou: não conta como troca de canal.
    if (retryTimer?.isActive ?? false) return;
    stallTimer?.cancel();
    if (!widget.live) {
      // Filme/episódio: volta a ligar e retoma no mesmo ponto.
      final delay = vodReconnect.delayFor(attempts + 1);
      if (delay == null) {
        setState(() {
          failed = true;
          reconnecting = false;
        });
        usageStats.error(live: false);
        checkConnection();
        return;
      }
      final at = player.state.position;
      setState(() {
        attempts++;
        reconnecting = true;
      });
      retryTimer = Timer(delay, () {
        if (mounted) openCurrent(at: at > Duration.zero ? at : null);
      });
      return;
    }
    // Outra versão do mesmo canal (pior qualidade): após 1 tentativa falhada.
    if (attempts >= 1 && stepDown()) return;
    // Fonte de reserva: após 2 tentativas falhadas na fonte principal, se o
    // operador publicou um URL alternativo, passa para ele antes do erro.
    if (!onBackup && attempts >= 2) {
      final backup = backupSources.backupFor(current);
      if (backup != null) {
        setState(() {
          onBackup = true;
          attempts = 0;
          reconnecting = true;
        });
        openCurrent();
        return;
      }
    }
    final delay = policy.delayFor(attempts + 1);
    if (delay == null) {
      setState(() {
        failed = true;
        reconnecting = false;
      });
      usageStats.error(live: true);
      checkConnection();
      return;
    }
    setState(() {
      attempts++;
      reconnecting = true;
    });
    retryTimer = Timer(delay, () {
      if (mounted) openCurrent();
    });
  }

  void retry() {
    retryTimer?.cancel();
    onlineTimer?.cancel();
    setState(() {
      onBackup = false; // "Tentar outra vez" volta à fonte principal.
      chooseVersion();
      failed = false;
      reconnecting = false;
      attempts = 0;
    });
    refocusPlayer();
    openCurrent();
  }

  /// Barra de toque do direto: sair, canal anterior/seguinte, pausa e
  /// opções. Cada toque mantém o mini-guia aberto mais 6 s.
  Widget liveTouchBar() {
    void keep(VoidCallback action) {
      action();
      if (mounted) setState(() => flashBanner(const Duration(seconds: 6)));
    }

    Widget button(String key, IconData icon, String label, VoidCallback? on) =>
        IconButton.filledTonal(
          key: ValueKey(key),
          tooltip: label,
          iconSize: 28,
          onPressed: on,
          icon: Icon(icon),
        );

    return Center(
      child: Material(
        key: const ValueKey('barra-toque-direto'),
        color: Brand.bg.withAlpha(0xdd),
        shape: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Wrap(
            spacing: 6,
            alignment: WrapAlignment.center,
            children: [
              button(
                'toque-sair',
                Icons.arrow_back,
                tr('Sair'),
                () => unawaited(Navigator.of(context).maybePop()),
              ),
              if (hasChannels)
                button(
                  'toque-canal-anterior',
                  Icons.keyboard_arrow_up,
                  tr('Canal anterior'),
                  () => keep(() => switchChannel(-1)),
                ),
              button(
                'toque-recuar',
                Icons.replay_10,
                tr('Recuar 10 s'),
                () => keep(() => seekBy(const Duration(seconds: -10))),
              ),
              StreamBuilder<bool>(
                stream: player.stream.playing,
                initialData: player.state.playing,
                builder: (context, snap) => button(
                  'toque-pausa',
                  snap.data == false ? Icons.play_arrow : Icons.pause,
                  snap.data == false ? tr('Continuar') : tr('Pausa'),
                  () => keep(() => unawaited(player.playOrPause())),
                ),
              ),
              if (hasChannels)
                button(
                  'toque-canal-seguinte',
                  Icons.keyboard_arrow_down,
                  tr('Canal seguinte'),
                  () => keep(() => switchChannel(1)),
                ),
              button(
                'toque-opcoes',
                Icons.tune,
                tr('Opções'),
                () => openOptions(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void flashBanner([Duration duration = const Duration(seconds: 4)]) {
    bannerTimer?.cancel();
    showBanner = true;
    loadEpg();
    bannerTimer = Timer(duration, () {
      if (mounted) setState(() => showBanner = false);
    });
  }

  void switchChannel(int step) {
    if (!hasChannels) return;
    goTo(wrapChannel(index, step, channels.length));
  }

  /// Volta ao canal visto antes (tecla LAST ou seta esquerda).
  void previousChannel() {
    final previous = previousIndex;
    if (previous != null && previous < channels.length) goTo(previous);
  }

  /// Minutos vistos no canal atual (estatísticas anónimas, se ligadas).
  void countWatched() {
    final since = watchingSince;
    if (!widget.live || since == null) return;
    watchingSince = null;
    usageStats.watched(current.title, DateTime.now().difference(since));
  }

  DateTime? watchingSince;

  void goTo(int target) {
    countWatched();
    retryTimer?.cancel();
    onlineTimer?.cancel();
    setState(() {
      previousIndex = index;
      index = target;
      current = channels[index];
      onBackup = false;
      chooseVersion();
      failed = false;
      reconnecting = false;
      attempts = 0;
      flashBanner();
    });
    refocusPlayer();
    startZap();
    openCurrent();
    remember();
    loadAspect();
  }

  @override
  void dispose() {
    playerGate.closed();
    countWatched();
    topBarTimer?.cancel();
    latencyTimer?.cancel();
    retryTimer?.cancel();
    stallTimer?.cancel();
    onlineTimer?.cancel();
    bannerTimer?.cancel();
    numberTimer?.cancel();
    resumedTimer?.cancel();
    nextTimer?.cancel();
    seekHintTimer?.cancel();
    saveProgress(force: true);
    pictureInPicture.inPip.removeListener(onPipChanged);
    miniWindow.active.removeListener(onMiniChanged);
    if (inMini) {
      unawaited(miniWindow.exit().then((_) => desktopFullScreen.release()));
    } else if (!releasedEarly) {
      unawaited(desktopFullScreen.release());
    }
    unawaited(mobileFullScreen.release());
    // Último leitor fechado: a janela nunca fica presa em ecrã inteiro.
    if (playerGate.openCount == 0 && !inMini) {
      unawaited(
        Future<void>.delayed(const Duration(milliseconds: 600), () {
          if (playerGate.openCount == 0) return desktopFullScreen.releaseAll();
        }),
      );
    }
    if (holdsDownloads) downloads.unsuspend();
    if (pipSupported) unawaited(pictureInPicture.setAutoEnter(false));
    keysFocus.dispose();
    // O que já foi traduzido fica guardado e continua da próxima vez.
    translating?.cancel();
    translateTick?.cancel();
    skipLearnTimer?.cancel();
    HardwareKeyboard.instance.removeHandler(onAnyKey);
    for (final subscription in subscriptions) {
      unawaited(subscription.cancel());
    }
    // Veio da pré-visualização: devolve o leitor à lista, que continua a
    // tocar o mesmo vídeo (ou o canal/episódio para onde se mudou).
    // Filmes e séries continuam no mini-leitor; canais na pré-visualização.
    final keep =
        !failed && !onBackup && version == null && casting == null && !inMini;
    if (keep &&
        !widget.live &&
        floatNow &&
        !player.state.completed &&
        player.state.duration > Duration.zero) {
      final episodes = widget.episodes;
      floatingPlayer.show(
        FloatingSession(
          entry: current,
          player: player,
          controller: controller,
          reopen: (session) => reopenFloating(session, episodes),
          onStop: (entry, position, duration) =>
              unawaited(watchProgress.record(entry, position, duration)),
        ),
      );
    } else if (keep &&
        (adopted != null || (widget.live && previewReturn.onOffered != null))) {
      previewReturn.offer(current.url, (player, controller));
    } else {
      player.dispose();
    }
    super.dispose();
  }

  // --- Lista rápida (OK duplo / clique direito duplo) ---
  late final SwitchList? movieList = widget.live || widget.episodes.isNotEmpty
      ? null
      : takeSwitchList(widget.entry.url);
  final okTwice = DoublePress(), rightTwice = DoublePress();

  /// Categorias da conta por país (canais ou filmes), para a lista rápida.
  late final SwitchCatalog? catalog = widget.episodes.isNotEmpty
      ? null
      : takeSwitchCatalog();
  bool showList = false;

  /// Título e itens da lista rápida (null se não houver para onde trocar).
  (String, List<PlaylistEntry>, int)? get quickList {
    if (widget.live && (hasChannels || catalog != null)) {
      return (tr('Canais'), channels, index);
    }
    if (widget.episodes.length > 1) {
      return (tr('Episódios'), widget.episodes, episode);
    }
    final movies = movieList;
    final entries =
        loadedMovies ??
        ((movies?.entries.isNotEmpty ?? false) ? movies!.entries : null);
    if (movies != null && entries != null && entries.length > 1) {
      final at = entries.indexWhere((e) => e.url == current.url);
      return (movies.title, entries, at < 0 ? 0 : at);
    }
    if (!widget.live && widget.episodes.isEmpty && catalog != null) {
      final list = entries ?? [current];
      final at = list.indexWhere((e) => e.url == current.url);
      return (tr('Filmes'), list, at < 0 ? 0 : at);
    }
    return null;
  }

  List<PlaylistEntry>? loadedMovies;
  bool get canQuickList =>
      quickList != null || (movieList?.load != null && loadedMovies == null);

  Future<void> openQuickList() async {
    if (casting != null) return;
    final load = movieList?.load;
    if (quickList == null && load != null && loadedMovies == null) {
      try {
        final list = await load().timeout(const Duration(seconds: 15));
        if (!mounted) return;
        setState(() => loadedMovies = list);
      } catch (_) {
        return;
      }
    }
    if (quickList == null || !mounted) return;
    setState(() {
      showList = true;
      showOptions = false;
      showBanner = false;
    });
  }

  void closeQuickList() {
    if (!showList) return;
    setState(() => showList = false);
    refocusPlayer();
  }

  /// Escolha na lista rápida: troca o conteúdo sem sair do ecrã inteiro
  /// (a lista pode ser de outra categoria).
  void pickFromList(List<PlaylistEntry> list, int i) {
    setState(() => showList = false);
    if (widget.live) {
      final changed = !identical(list, channels);
      if (changed) setState(() => channels = list);
      goTo(i);
      // O canal anterior era da outra lista: o "voltar ao anterior" deixa
      // de apontar para ele.
      if (changed) previousIndex = null;
      return;
    }
    if (widget.episodes.isEmpty) loadedMovies = list;
    saveProgress(force: true);
    nextTimer?.cancel();
    setState(() {
      nextCountdown = null;
      if (widget.episodes.isNotEmpty) episode = i;
      current = list[i];
      failed = false;
    });
    refocusPlayer();
    openCurrent();
  }

  /// OK do comando: a 2.ª pressão rápida abre a lista (desfaz a pausa que a
  /// 1.ª fez num filme).
  void onOkPress(VoidCallback single) {
    if (okTwice.press() && canQuickList) {
      if (!widget.live && !player.state.playing) unawaited(player.play());
      unawaited(openQuickList());
      return;
    }
    single();
  }

  /// Clique direito: abre as opções; o 2.º seguido troca pela lista.
  void onRightClick() {
    if (rightTwice.press() && canQuickList) {
      if (showOptions) closeOptions();
      unawaited(openQuickList());
      return;
    }
    showOptions ? closeOptions() : openOptions();
  }

  /// PC: ao voltar à lista, o ecrã inteiro já foi largado (com a janela
  /// invisível) e o dispose não o volta a largar.
  bool releasedEarly = false, leaving = false;

  /// Voltar do ecrã inteiro para a lista sem saltos (PC).
  void leaveSmoothly(Object? result) {
    if (leaving) return;
    leaving = true;
    releasedEarly = true;
    final navigator = Navigator.of(context);
    unawaited(
      desktopFullScreen.releaseWith(() async {
        if (!mounted) return;
        setState(() {});
        await Future<void>.delayed(Duration.zero);
        if (navigator.mounted) navigator.pop(result);
        // A lista acaba de aparecer por baixo antes de a janela voltar.
        await Future<void>.delayed(const Duration(milliseconds: 130));
      }),
    );
  }

  bool get smoothLeave =>
      desktopFullScreen.enabled && desktopFullScreen.isOn && !inMini;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !showList && (leaving || !smoothLeave),
    onPopInvokedWithResult: (didPop, result) {
      if (didPop) return;
      if (showList) {
        closeQuickList();
      } else {
        leaveSmoothly(result);
      }
    },
    child: screenBody(),
  );

  Widget screenBody() => inMini
      ? MiniPlayerFrame(
          onRestore: () => unawaited(miniWindow.exit()),
          child: compactVideo(),
        )
      : inPip
      ? compactVideo()
      : fullPlayer();

  /// Na janela pequena só o vídeo, sem barra nem avisos.
  Widget compactVideo() => ColoredBox(
    color: Colors.black,
    child: Center(
      child: Video(
        controller: controller,
        fit: aspect.boxFit,
        aspectRatio: aspect.ratio,
        controls: NoVideoControls,
      ),
    ),
  );

  /// Barra de cima (nome do canal + voltar): por cima do vídeo e some
  /// sozinha, como noutros leitores; volta ao mexer o rato ou tocar.
  bool showTopBar = true;
  bool holdsDownloads = false;
  Timer? topBarTimer;

  void wakeTopBar() {
    topBarTimer?.cancel();
    topBarTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && showTopBar && !showOptions) {
        setState(() => showTopBar = false);
      }
    });
    if (!showTopBar && mounted) setState(() => showTopBar = true);
  }

  /// Botões da barra de baixo (legendas, áudio, TV, opções, janela),
  /// como nos leitores do mercado. Também nos filmes, dentro dos
  /// controlos do media_kit.
  List<Widget> barButtons() {
    Widget button(String key, IconData icon, String tip, VoidCallback on) =>
        ExcludeFocus(
          child: IconButton(
            key: ValueKey(key),
            tooltip: tip,
            color: Colors.white,
            icon: Icon(icon),
            onPressed: on,
          ),
        );
    final desktop = MiniWindow.isDesktopWindow;
    return [
      button(
        'barra-legendas',
        Icons.closed_caption_outlined,
        tr('Legendas'),
        () => openOptions(OptionsSection.subtitles),
      ),
      button(
        'barra-audio',
        Icons.audiotrack_outlined,
        tr('Áudio'),
        () => openOptions(OptionsSection.audio),
      ),
      button(
        'barra-transmitir',
        casting == null ? Icons.cast : Icons.cast_connected,
        casting == null
            ? tr('Enviar para a TV')
            : tr('A enviar para {0}', [casting!.name]),
        () => unawaited(startCast()),
      ),
      button(
        'barra-opcoes',
        Icons.tune,
        tr('Opções (áudio, legendas, qualidade…)'),
        () => openOptions(),
      ),
      if (desktop) ...[
        button(
          'barra-mini',
          Icons.picture_in_picture_alt_outlined,
          tr('Mini-leitor'),
          enterMini,
        ),
        button(
          'barra-ecra-inteiro',
          desktopFullScreen.isOn ? Icons.fullscreen_exit : Icons.fullscreen,
          desktopFullScreen.isOn
              ? tr('Sair do ecrã inteiro (F11)')
              : tr('Ecrã inteiro (F11)'),
          () => unawaited(
            desktopFullScreen.toggle().then((_) {
              if (mounted) setState(() {});
            }),
          ),
        ),
      ],
    ];
  }

  /// Filmes e séries: barra de baixo do media_kit com os nossos botões.
  Widget vodControlsTheme(Widget child) {
    final buttons = barButtons();
    if (MiniWindow.isDesktopWindow) {
      final data = kDefaultMaterialDesktopVideoControlsThemeData.copyWith(
        bottomButtonBar: [
          const MaterialDesktopPlayOrPauseButton(),
          const MaterialDesktopVolumeButton(),
          const MaterialDesktopPositionIndicator(),
          const Spacer(),
          ...buttons,
        ],
      );
      return MaterialDesktopVideoControlsTheme(
        normal: data,
        fullscreen: data,
        child: child,
      );
    }
    final data = kDefaultMaterialVideoControlsThemeData.copyWith(
      bottomButtonBar: [
        const MaterialPositionIndicator(),
        const Spacer(),
        ...buttons,
      ],
    );
    return MaterialVideoControlsTheme(
      normal: data,
      fullscreen: data,
      child: child,
    );
  }

  /// Direto no PC: barra de baixo com o rato (o toque tem a sua).
  Widget liveBottomBar() {
    Widget button(String key, IconData icon, String tip, VoidCallback on) =>
        ExcludeFocus(
          child: IconButton(
            key: ValueKey(key),
            tooltip: tip,
            color: Colors.white,
            icon: Icon(icon),
            onPressed: on,
          ),
        );
    return Positioned(
      key: const ValueKey('barra-baixo-direto'),
      left: 0,
      right: 0,
      bottom: 0,
      child: IgnorePointer(
        ignoring: !showTopBar,
        child: AnimatedOpacity(
          opacity: showTopBar ? 1 : 0,
          duration: const Duration(milliseconds: 250),
          child: DecoratedBox(
            decoration: BoxDecoration(color: Brand.bg.withAlpha(0xb3)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  if (hasChannels)
                    button(
                      'barra-canal-anterior',
                      Icons.keyboard_arrow_up,
                      tr('Canal anterior'),
                      () => switchChannel(-1),
                    ),
                  StreamBuilder<bool>(
                    stream: player.stream.playing,
                    initialData: player.state.playing,
                    builder: (context, snap) => button(
                      'barra-pausa',
                      snap.data == false ? Icons.play_arrow : Icons.pause,
                      snap.data == false ? tr('Continuar') : tr('Pausa'),
                      () => unawaited(player.playOrPause()),
                    ),
                  ),
                  if (hasChannels)
                    button(
                      'barra-canal-seguinte',
                      Icons.keyboard_arrow_down,
                      tr('Canal seguinte'),
                      () => switchChannel(1),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      current.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ...barButtons(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget topBar() => Positioned(
    key: const ValueKey('barra-leitor'),
    top: 0,
    left: 0,
    right: 0,
    child: IgnorePointer(
      ignoring: !showTopBar,
      child: AnimatedOpacity(
        opacity: showTopBar ? 1 : 0,
        duration: const Duration(milliseconds: 250),
        child: AppBar(
          title: Text(current.title),
          backgroundColor: Brand.bg.withAlpha(0xb3),
          elevation: 0,
          scrolledUnderElevation: 0,
          // Toque (telemóvel/PC): enviar para a TV e opções à vista. Fora
          // do caminho do comando, que usa as teclas do leitor.
          // Enviar para a TV, opções, mini-leitor e ecrã inteiro estão na
          // barra de baixo, como nos outros leitores. Em cima só a janela.
          actions: [
            // Telemóvel em direto: sem barra de baixo do media_kit.
            if (!MiniWindow.isDesktopWindow && widget.live) ...[
              ExcludeFocus(
                child: IconButton(
                  key: const ValueKey('barra-opcoes'),
                  tooltip: tr('Opções (áudio, legendas, qualidade…)'),
                  icon: const Icon(Icons.tune),
                  onPressed: () => openOptions(),
                ),
              ),
            ],
            if (MiniWindow.isDesktopWindow) ...[
              ExcludeFocus(
                child: IconButton(
                  key: const ValueKey('barra-minimizar'),
                  tooltip: tr('Minimizar'),
                  icon: const Icon(Icons.minimize),
                  onPressed: () => unawaited(windowManager.minimize()),
                ),
              ),
              ExcludeFocus(
                child: IconButton(
                  key: const ValueKey('barra-fechar'),
                  tooltip: tr('Fechar o leitor (Esc)'),
                  icon: const Icon(Icons.close),
                  onPressed: () => unawaited(Navigator.of(context).maybePop()),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  Widget fullPlayer() => Scaffold(
    backgroundColor: Colors.black,
    body: MouseRegion(
      // Rato parado com a barra escondida: esconde também o ponteiro.
      cursor: showTopBar || showOptions
          ? MouseCursor.defer
          : SystemMouseCursors.none,
      onHover: (_) => wakeTopBar(),
      child: Listener(
        onPointerDown: (_) {
          autoRuns = 0;
          wakeTopBar();
        },
        child: Stack(
          children: [
            Positioned.fill(child: playerBody()),
            topBar(),
            if (widget.live &&
                MiniWindow.isDesktopWindow &&
                !showOptions &&
                !inMini)
              liveBottomBar(),
            if (showList && quickList != null)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: closeQuickList,
                  child: Builder(
                    builder: (_) {
                      final (title, entries, at) = quickList!;
                      return QuickSwitchPanel(
                        title: title,
                        entries: entries,
                        current: at,
                        onPick: pickFromList,
                        onClose: closeQuickList,
                        catalog: catalog,
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget playerBody() => TvPlayerKeys(
    onToggle: casting != null
        ? () {}
        : widget.live
        ? () => onOkPress(onOk)
        : skipVisible
        ? skipIntro
        : () => onOkPress(() => unawaited(player.playOrPause())),
    onFullScreen: desktopFullScreen.enabled
        ? () => unawaited(desktopFullScreen.toggle())
        : null,
    onPlay: () => unawaited(player.play()),
    onPause: () => unawaited(player.pause()),
    onChannelUp: hasChannels ? () => switchChannel(-1) : null,
    onChannelDown: hasChannels ? () => switchChannel(1) : null,
    onPreviousChannel: hasChannels ? previousChannel : null,
    onInfo: widget.live
        ? () => setState(() => flashBanner(const Duration(seconds: 5)))
        : null,
    onDigit: hasChannels ? onDigit : null,
    onOptions: () => openOptions(),
    // PC: setas saltam 10 s em filmes/séries; opções no clique direito.
    onSeek: !widget.live && desktopPlayer
        ? (dir) => seekBy(Duration(seconds: 10 * dir))
        : null,
    onGuide: widget.live && currentGuideContext != null ? openGuide : null,
    enabled: !showOptions && !failed && nextCountdown == null && !askStill,
    focusNode: keysFocus,
    child: Stack(
      alignment: Alignment.center,
      children: [
        if (typedNumber.isNotEmpty)
          Positioned(
            right: 32,
            top: 24,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Brand.bg.withAlpha(0xdd),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Brand.accent),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Text(
                    typedNumber,
                    style: const TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (failed)
          PlaybackErrorCard(
            offline: offline,
            live: widget.live,
            onRetry: retry,
            onPrevious: hasChannels && previousIndex != null
                ? previousChannel
                : null,
            onLeave: () => unawaited(Navigator.of(context).maybePop()),
          )
        else
          PlayerGestures(
            onTap: onTouchTap,
            onDoubleTap: onTouchDoubleTap,
            onSwipe: onTouchSwipe,
            onLongPress: showOptions ? null : () => openOptions(),
            onSecondaryClick: onRightClick,
            onWheel: showOptions ? null : onWheel,
            child: Center(
              child: vodControlsTheme(
                Video(
                  controller: controller,
                  fit: aspect.boxFit,
                  aspectRatio: aspect.ratio,
                  // Em direto, o clique é da app (mostra agora/a seguir);
                  // os controlos do media_kit pausavam o canal no PC.
                  controls: widget.live
                      ? NoVideoControls
                      : AdaptiveVideoControls,
                ),
              ),
            ),
          ),
        if (seekHint != null && !failed)
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Brand.bg.withAlpha(0xdd),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                child: Text(
                  seekHint!,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        // Indicador de pausa visível de longe quando se usa o comando.
        if (!failed)
          StreamBuilder<bool>(
            stream: player.stream.playing,
            initialData: adopted == null || player.state.playing,
            builder: (context, snapshot) =>
                snapshot.data == false && !reconnecting
                ? const IgnorePointer(
                    child: Icon(
                      Icons.pause_circle_filled,
                      size: 96,
                      color: Color(0xccffffff),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        if (reconnecting && !failed)
          const IgnorePointer(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 12),
                Text('Sinal perdido. A religar…'),
              ],
            ),
          ),
        if (showBanner)
          Positioned(
            left: 24,
            top: 24,
            child: IgnorePointer(
              child: MiniGuide(
                number: hasChannels ? index + 1 : null,
                title: current.title,
                logo: current.logo,
                programs: programs,
                now: DateTime.now(),
              ),
            ),
          ),
        // Toque (telemóvel/tablet): botões à vista com o mini-guia, em vez
        // de só gestos escondidos. Com comando ou rato não aparecem.
        if (widget.live &&
            showBanner &&
            !failed &&
            !showOptions &&
            FocusManager.instance.highlightMode == FocusHighlightMode.touch)
          Positioned(
            left: 12,
            right: 12,
            bottom: 24,
            child: ExcludeFocus(child: liveTouchBar()),
          ),
        if (onBackup && !failed)
          Positioned(
            right: 24,
            bottom: 32,
            child: IgnorePointer(
              child: Chip(
                avatar: Icon(Icons.swap_horiz, size: 18),
                label: Text(tr('Fonte de reserva')),
              ),
            ),
          ),
        if (widget.live &&
            !failed &&
            (steppedDown || (showBanner && version != null)))
          Positioned(
            right: 24,
            bottom: onBackup ? 80 : 32,
            child: IgnorePointer(
              child: Chip(
                key: const ValueKey('versao-canal'),
                avatar: Icon(
                  steppedDown ? Icons.network_check : Icons.hd,
                  size: 18,
                ),
                label: Text(versionLabel),
              ),
            ),
          ),
        if (widget.live && weakNetwork && !failed)
          Positioned(
            left: 24,
            right: 24,
            top: 24,
            child: IgnorePointer(
              child: Center(
                child: Card(
                  key: const ValueKey('aviso-rede'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Text(
                      tierOf(playing.title) == null
                          ? tr(
                              'A rede não está a chegar para este canal. Ligue por cabo ou Wi-Fi de 5 GHz.',
                            )
                          : tr(
                              'A rede não está a chegar para {0}. Ligue por cabo, Wi-Fi de 5 GHz ou escolha Poupar dados em Definições.',
                              [tierOf(playing.title)!.label],
                            ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (casting != null) castOverlay(),
        if (resumedAt != null && !failed)
          Positioned(
            left: 24,
            bottom: 32,
            child: IgnorePointer(
              child: Chip(
                avatar: const Icon(Icons.history, size: 18),
                label: Text(
                  tr('A continuar de {0}', [formatPosition(resumedAt!)]),
                ),
              ),
            ),
          ),
        if (skipVisible && nextCountdown == null && !showOptions)
          Positioned(
            right: MediaQuery.sizeOf(context).shortestSide < 600 ? 16 : 32,
            bottom: MediaQuery.sizeOf(context).shortestSide < 600 ? 72 : 96,
            child: FilledButton.icon(
              key: const ValueKey('saltar-generico'),
              onPressed: skipIntro,
              icon: const Icon(Icons.fast_forward_rounded),
              label: Text(tr('Saltar genérico')),
            ),
          ),
        if (askStill)
          Positioned.fill(
            child: StillWatchingCard(
              onContinue: keepWatching,
              onExit: () => Navigator.of(context).maybePop(),
            ),
          ),
        if (nextCountdown != null && hasNextEpisode)
          Positioned(
            right: 32,
            bottom: 32,
            child: NextEpisodeCard(
              title: widget.episodes[episode + 1].title,
              seconds: nextCountdown!,
              onPlay: playNextEpisode,
              onCancel: cancelNext,
            ),
          ),
        if (showStats)
          Positioned(
            top: 16,
            left: 16,
            child: PlayerStatsOverlay(
              player: player,
              firstFrame: firstFrame,
              fromPreview: adopted != null,
              onClose: () => setState(() => showStats = false),
            ),
          ),
        // Por cima do vídeo e dos avisos (antes ficava escondido por baixo).
        if (translating != null) translateBadge(),
        if (showOptions) Positioned.fill(child: optionsPanel()),
      ],
    ),
  );
}
