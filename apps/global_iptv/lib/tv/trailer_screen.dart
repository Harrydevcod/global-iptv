import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/trailer_source.dart';

/// Comandos para o leitor do trailer (JavaScript na página do YouTube).
typedef TrailerCommand = void Function(String js);

/// Constrói a vista do leitor. Recebe a página, quem avisa de erro e quem
/// guarda a função para mandar comandos. Nos testes é substituída.
typedef TrailerViewBuilder =
    Widget Function(
      String html,
      void Function(String reason) onError,
      void Function(TrailerCommand send) onReady,
    );

/// Trailer a tocar dentro da app, em ecrã inteiro, no leitor oficial do
/// YouTube. OK/espaço pausa, setas ±10 s, Voltar/Esc fecha. Se o YouTube
/// não deixar (vídeo bloqueado, sem WebView na box), oferece abrir fora.
class TrailerScreen extends StatefulWidget {
  const TrailerScreen({
    super.key,
    required this.url,
    this.title = 'Trailer',
    this.viewBuilder,
  });

  final Uri url;
  final String title;
  final TrailerViewBuilder? viewBuilder;

  @override
  State<TrailerScreen> createState() => _TrailerScreenState();
}

class _TrailerScreenState extends State<TrailerScreen> {
  late final String? id = youtubeIdOf(widget.url.toString());
  String? error;
  TrailerCommand? send;

  @override
  void initState() {
    super.initState();
    if (id == null) error = 'Este trailer não é do YouTube.';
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
    String html,
    void Function(String reason) onError,
    void Function(TrailerCommand send) onReady,
  ) => InAppWebView(
    initialData: InAppWebViewInitialData(
      data: html,
      baseUrl: WebUri('https://www.youtube-nocookie.com'),
    ),
    initialSettings: InAppWebViewSettings(
      mediaPlaybackRequiresUserGesture: false,
      allowsInlineMediaPlayback: true,
      transparentBackground: true,
      supportZoom: false,
    ),
    onWebViewCreated: (c) {
      c.addJavaScriptHandler(
        handlerName: 'error',
        callback: (args) {
          final code = args.isEmpty ? null : args.first;
          onError(
            code == 101 || code == 150 || code == 153
                ? 'O dono deste trailer não deixa vê-lo fora do YouTube.'
                : 'Não foi possível tocar o trailer aqui.',
          );
        },
      );
      onReady((js) => unawaited(c.evaluateJavascript(source: js)));
    },
    onReceivedError: (_, request, _) {
      if (request.isForMainFrame ?? false) {
        onError('Sem ligação ao YouTube.');
      }
    },
  );

  Widget player() {
    final html = trailerEmbedHtml(id!);
    void ready(TrailerCommand s) => send = s;
    final build = widget.viewBuilder;
    if (build != null) return build(html, fail, ready);
    try {
      return webView(html, fail, ready);
    } catch (_) {
      // Box sem WebView: fica a opção de abrir no YouTube.
      scheduleMicrotask(
        () => fail('Este aparelho não consegue mostrar o leitor do YouTube.'),
      );
      return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): close,
        const SingleActivator(LogicalKeyboardKey.goBack): close,
        const SingleActivator(LogicalKeyboardKey.select): () =>
            send?.call('toggle()'),
        const SingleActivator(LogicalKeyboardKey.enter): () =>
            send?.call('toggle()'),
        const SingleActivator(LogicalKeyboardKey.space): () =>
            send?.call('toggle()'),
        const SingleActivator(LogicalKeyboardKey.mediaPlayPause): () =>
            send?.call('toggle()'),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            send?.call('jump(-10)'),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            send?.call('jump(10)'),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
                  child: Row(
                    children: [
                      IconButton(
                        key: const ValueKey('trailer-fechar'),
                        tooltip: 'Fechar (Voltar)',
                        onPressed: close,
                        icon: const Icon(Icons.arrow_back),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Trailer · ${widget.title}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (error == null)
                        TextButton.icon(
                          key: const ValueKey('trailer-abrir-fora'),
                          onPressed: () => unawaited(openOutside()),
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: const Text('YouTube'),
                        ),
                    ],
                  ),
                ),
                Expanded(child: error == null ? player() : failure()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget failure() => Center(
    key: const ValueKey('trailer-erro'),
    child: Padding(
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
            children: [
              FilledButton.icon(
                key: const ValueKey('trailer-youtube'),
                autofocus: true,
                onPressed: () => unawaited(openOutside()),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Abrir no YouTube'),
              ),
              OutlinedButton(
                key: const ValueKey('trailer-fechar-erro'),
                onPressed: close,
                child: const Text('Fechar'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
