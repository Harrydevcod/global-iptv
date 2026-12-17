/// Trailers: o fornecedor Xtream dá um endereço/id do YouTube. Tocam no
/// leitor oficial do YouTube incorporado (iframe), dentro da app.
library;

/// Id do vídeo de um endereço do YouTube (watch?v=, youtu.be, embed,
/// shorts) ou o próprio id de 11 caracteres.
String? youtubeIdOf(String raw) {
  final text = raw.trim();
  final valid = RegExp(r'^[\w-]{11}$');
  if (valid.hasMatch(text)) return text;
  final uri = Uri.tryParse(text);
  if (uri == null) return null;
  final host = uri.host.toLowerCase();
  String? id;
  if (host.endsWith('youtu.be')) {
    id = uri.pathSegments.isEmpty ? null : uri.pathSegments.first;
  } else if (host.contains('youtube')) {
    id = uri.queryParameters['v'];
    final seg = uri.pathSegments;
    if (id == null &&
        seg.length >= 2 &&
        ['embed', 'shorts', 'v'].contains(seg[0])) {
      id = seg[1];
    }
  }
  return id != null && valid.hasMatch(id) ? id : null;
}

/// Página com o leitor do YouTube (IFrame API), a ocupar o ecrã todo e a
/// começar sozinho. Erros e fim do vídeo são avisados à app.
String trailerEmbedHtml(String id) {
  if (!RegExp(r'^[\w-]{11}$').hasMatch(id)) {
    throw ArgumentError.value(id, 'id');
  }
  return '''
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
  html, body { margin: 0; height: 100%; background: #000; overflow: hidden; }
  #player { position: absolute; inset: 0; width: 100%; height: 100%; }
</style>
</head>
<body>
<div id="player"></div>
<script>
  function tell(name, value) {
    if (window.flutter_inappwebview) {
      window.flutter_inappwebview.callHandler(name, value);
    }
  }
  var tag = document.createElement('script');
  tag.src = 'https://www.youtube.com/iframe_api';
  document.head.appendChild(tag);
  var player;
  function onYouTubeIframeAPIReady() {
    player = new YT.Player('player', {
      videoId: '$id',
      host: 'https://www.youtube-nocookie.com',
      playerVars: {
        autoplay: 1, playsinline: 1, rel: 0, modestbranding: 1,
        fs: 0, iv_load_policy: 3, hl: 'pt'
      },
      events: {
        onReady: function (e) { e.target.playVideo(); tell('ready', 1); },
        onError: function (e) { tell('error', e.data); },
        onStateChange: function (e) { tell('state', e.data); }
      }
    });
  }
  function toggle() {
    if (!player) return;
    if (player.getPlayerState() === 1) player.pauseVideo();
    else player.playVideo();
  }
  function jump(s) {
    if (!player) return;
    player.seekTo(Math.max(0, player.getCurrentTime() + s), true);
  }
</script>
</body>
</html>
''';
}
