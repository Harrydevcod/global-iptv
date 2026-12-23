import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/trailer_finder.dart';
import '../core/trailer_source.dart';
import '../core/xtream.dart';
import '../l10n/strings.dart';

/// Comandos para o leitor do trailer (JavaScript na página do YouTube).
typedef TrailerCommand = void Function(String js);

/// O que mostrar: a página do leitor (vídeo conhecido) ou uma página do
/// YouTube (pesquisa, quando não se sabe qual é o trailer).
typedef TrailerContent = ({String? html, Uri? page});

/// Constrói a vista do leitor. Nos testes é substituída.
typedef TrailerViewBuilder =
    Widget Function(
      TrailerContent content,
      void Function(String reason) onError,
      void Function(TrailerCommand send) onReady,
    );

/// Mostra o trailer dentro da app: recolhido (janela no ecrã) ou em ecrã
/// inteiro, conforme [mode] (por defeito, a escolha de Definições).
Future<void> showTrailer(
  BuildContext context,
  Uri url, {
  String title = 'Trailer',
  TrailerMode? mode,
  TrailerViewBuilder? viewBuilder,
}) async {
  if (mode == null) await trailerFinder.load();
  if (!context.mounted) return;
  final chosen = mode ?? trailerFinder.mode;
  var next = chosen;
  final navigator = Navigator.of(context);
  void toggle() {
    next = next == TrailerMode.compact
        ? TrailerMode.fullscreen
        : TrailerMode.compact;
    navigator.pop(true);
  }

  final switched = chosen == TrailerMode.compact
      ? await showDialog<bool>(
          context: context,
          barrierColor: const Color(0x99000000),
          builder: (dialogContext) {
            final size = MediaQuery.sizeOf(dialogContext);
            final width = math.min(960.0, size.width * 0.72);
            return Dialog(
              key: const ValueKey('trailer-recolhido'),
              backgroundColor: Colors.black,
              insetPadding: const EdgeInsets.all(24),
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              child: SizedBox(
                width: width,
                height: math.min(width * 9 / 16 + 56, size.height * 0.85),
                child: TrailerScreen(
                  url: url,
                  title: title,
                  compact: true,
                  onToggleSize: toggle,
                  viewBuilder: viewBuilder,
                ),
              ),
            );
          },
        )
      : await navigator.push<bool>(
          MaterialPageRoute(
            builder: (_) => TrailerScreen(
              url: url,
              title: title,
              onToggleSize: toggle,
              viewBuilder: viewBuilder,
            ),
          ),
        );
  if (switched == true && context.mounted) {
    await showTrailer(
      context,
      url,
      title: title,
      mode: next,
      viewBuilder: viewBuilder,
    );
  }
}

/// Trailer de um título: o do catálogo; senão procura no TMDB/YouTube
/// (chaves em Definições); senão abre a pesquisa do YouTube dentro da app.
Future<void> playTrailerFor(
  BuildContext context,
  XtreamItem item, {
  Uri? catalogUrl,
}) async {
  var url = catalogUrl;
  if (url == null) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(tr('A procurar o trailer…')),
        duration: Duration(seconds: 2),
      ),
    );
    url = await trailerFinder.find(item);
    messenger?.hideCurrentSnackBar();
  }
  if (!context.mounted) return;
  await showTrailer(context, url ?? youtubeSearchUrl(item), title: item.name);
}

/// Trailer dentro da app no leitor oficial do YouTube. OK/espaço pausa,
/// setas ±10 s, Voltar/Esc fecha. Se o YouTube não deixar (vídeo bloqueado,
/// sem WebView na box), oferece abrir fora.
class TrailerScreen extends StatefulWidget {
  const TrailerScreen({
    super.key,
    required this.url,
    this.title = 'Trailer',
    this.compact = false,
    this.onToggleSize,
    this.viewBuilder,
  });

  final Uri url;
  final String title;

  /// Janela recolhida (dentro de um diálogo) em vez de ecrã inteiro.
  final bool compact;

  /// Botão "Ecrã inteiro" / "Recolher".
  final VoidCallback? onToggleSize;
  final TrailerViewBuilder? viewBuilder;

  @override
  State<TrailerScreen> createState() => _TrailerScreenState();
}

class _TrailerScreenState extends State<TrailerScreen> {
  late final String? id = youtubeIdOf(widget.url.toString());
  late final bool youtubePage =
      id == null &&
      widget.url.scheme == 'https' &&
      widget.url.host.endsWith('youtube.com');
  String? error;
  TrailerCommand? send;

  @override
  void initState() {
    super.initState();
    if (id == null && !youtubePage) {
      error = tr('Este trailer não é do YouTube.');
    }
  }

  void fail(String reason) {
    if (!mounted || error != null) return;
    setState(() => error = reason);
  }

  void close() => Navigator.maybePop(context);

  Future<void> openOutside() async {
    await launchUrl(widget.url, mode: LaunchMode.externalApplication);
    if (mounted) close();
  }

  Widget webView(
    TrailerContent content,
    void Function(String reason) onError,
    void Function(TrailerCommand send) onReady,
  ) => InAppWebView(
    initialData: content.html == null
        ? null
        : InAppWebViewInitialData(
            data: content.html!,
            baseUrl: WebUri('https://www.youtube-nocookie.com'),
          ),
    initialUrlRequest: content.page == null
        ? null
        : URLRequest(url: WebUri.uri(content.page!)),
    initialSettings: InAppWebViewSettings(
      mediaPlaybackRequiresUserGesture: false,
      allowsInlineMediaPlayback: true,
      transparentBackground: true,
      supportZoom: false,
    ),
    // Na pesquisa, só páginas do YouTube (o resto abre fora da app).
    shouldOverrideUrlLoading: (_, action) async {
      final host = action.request.url?.host ?? '';
      if (content.page == null ||
          host.endsWith('youtube.com') ||
          host.endsWith('youtube-nocookie.com') ||
          host.endsWith('google.com') ||
          host.endsWith('gstatic.com')) {
        return NavigationActionPolicy.ALLOW;
      }
      return NavigationActionPolicy.CANCEL;
    },
    onWebViewCreated: (c) {
      c.addJavaScriptHandler(
        handlerName: 'error',
        callback: (args) {
          final code = args.isEmpty ? null : args.first;
          onError(
            code == 101 || code == 150 || code == 153
                ? tr('O dono deste trailer não deixa vê-lo fora do YouTube.')
                : tr('Não foi possível tocar o trailer aqui.'),
          );
        },
      );
      onReady((js) => unawaited(c.evaluateJavascript(source: js)));
    },
    onReceivedError: (_, request, _) {
      if (request.isForMainFrame ?? false) {
        onError(tr('Sem ligação ao YouTube.'));
      }
    },
  );

  Widget player() {
    final TrailerContent content = id != null
        ? (html: trailerEmbedHtml(id!), page: null)
        : (html: null, page: widget.url);
    void ready(TrailerCommand s) => send = s;
    final build = widget.viewBuilder;
    if (build != null) return build(content, fail, ready);
    try {
      return webView(content, fail, ready);
    } catch (_) {
      // Box sem WebView: fica a opção de abrir no YouTube.
      scheduleMicrotask(
        () =>
            fail(tr('Este aparelho não consegue mostrar o leitor do YouTube.')),
      );
      return const SizedBox.shrink();
    }
  }

  void command(String js) {
    // Na página de pesquisa as teclas são da própria página.
    if (id != null) send?.call(js);
  }

  @override
  Widget build(BuildContext context) {
    final header = Padding(
      padding: EdgeInsets.fromLTRB(8, widget.compact ? 4 : 8, 8, 4),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('trailer-fechar'),
            tooltip: tr('Fechar (Voltar)'),
            onPressed: close,
            icon: Icon(widget.compact ? Icons.close : Icons.arrow_back),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              youtubePage
                  ? tr('Trailer   {0} (pesquisa no YouTube)', [widget.title])
                  : 'Trailer   ${widget.title}',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: widget.compact ? 15 : 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (widget.onToggleSize != null)
            IconButton(
              key: const ValueKey('trailer-tamanho'),
              tooltip: widget.compact ? 'Ecrã inteiro' : 'Recolher',
              onPressed: widget.onToggleSize,
              icon: Icon(
                widget.compact ? Icons.fullscreen : Icons.fullscreen_exit,
              ),
            ),
          if (error == null)
            IconButton(
              key: const ValueKey('trailer-abrir-fora'),
              tooltip: tr('Abrir na app do YouTube'),
              onPressed: () => unawaited(openOutside()),
              icon: const Icon(Icons.open_in_new, size: 20),
            ),
        ],
      ),
    );
    final body = Column(
      children: [
        header,
        Expanded(child: error == null ? player() : failure()),
      ],
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): close,
        const SingleActivator(LogicalKeyboardKey.goBack): close,
        const SingleActivator(LogicalKeyboardKey.select): () =>
            command('toggle()'),
        const SingleActivator(LogicalKeyboardKey.enter): () =>
            command('toggle()'),
        const SingleActivator(LogicalKeyboardKey.space): () =>
            command('toggle()'),
        const SingleActivator(LogicalKeyboardKey.mediaPlayPause): () =>
            command('toggle()'),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            command('jump(-10)'),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            command('jump(10)'),
      },
      child: Focus(
        autofocus: true,
        child: widget.compact
            ? Material(color: Colors.black, child: body)
            : Scaffold(
                backgroundColor: Colors.black,
                body: SafeArea(child: body),
              ),
      ),
    );
  }

  Widget failure() => Center(
    key: const ValueKey('trailer-erro'),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.smart_display_outlined, size: 48),
          const SizedBox(height: 12),
          Text(error!, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                key: const ValueKey('trailer-youtube'),
                autofocus: true,
                onPressed: () => unawaited(openOutside()),
                icon: const Icon(Icons.open_in_new),
                label: Text(tr('Abrir no YouTube')),
              ),
              OutlinedButton(
                key: const ValueKey('trailer-fechar-erro'),
                onPressed: close,
                child: Text(tr('Fechar')),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
