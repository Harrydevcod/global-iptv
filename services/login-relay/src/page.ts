// Página que o telemóvel abre ao ler o QR da TV (conta, ou m=sub ficheiro de
// legenda, ou m=keys chaves das legendas/IA). Cifra os dados com a
// chave do #fragmento (AES-256-GCM, WebCrypto) e só envia o texto cifrado.
export const phonePage = `<!doctype html>
<html lang="pt">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>GLOBAL IPTV</title>
<style>
  *{box-sizing:border-box}
  body{margin:0;background:#090e1c;color:#fff;font:16px/1.45 system-ui,-apple-system,Segoe UI,Roboto,sans-serif}
  main{max-width:440px;margin:0 auto;padding:28px 20px 40px}
  .brand{display:flex;align-items:center;gap:10px;font-weight:800;letter-spacing:1px}
  .dot{width:28px;height:28px;border-radius:50%;background:radial-gradient(circle at 35% 35%,#a77cff,#3b2f63);box-shadow:0 0 0 2px #ff9800}
  h1{font-size:24px;margin:22px 0 6px}
  p.muted{color:#b6bfd3;margin:0 0 20px;font-size:14px}
  label{display:block;font-size:13px;color:#cac4d0;margin:14px 0 6px}
  .field{position:relative}
  input{width:100%;height:50px;border-radius:12px;border:1px solid #4a4458;background:#151b2d;color:#fff;font-size:17px;padding:0 14px}
  input:focus{outline:none;border-color:#a77cff;box-shadow:0 0 0 2px rgba(167,124,255,.35)}
  .eye{position:absolute;right:6px;top:5px;width:40px;height:40px;border:0;border-radius:50%;background:transparent;color:#e6e1e5;font-size:13px}
  .pw input{padding-right:56px}
  details{margin-top:14px;color:#b6bfd3;font-size:14px}
  button.send{margin-top:24px;width:100%;height:52px;border:0;border-radius:26px;background:#a77cff;color:#000;font-size:17px;font-weight:700}
  button.send:disabled{opacity:.5}
  .msg{margin-top:16px;font-size:15px;min-height:22px}
  .err{color:#ff8a80}
  .ok{color:#9be7a5}
  .done{text-align:center;padding-top:40px}
  .done .big{font-size:48px}
  .note{margin-top:26px;font-size:12px;color:#8a90a3}
  .hide{display:none}
  select{width:100%;height:50px;border-radius:12px;border:1px solid #4a4458;background:#151b2d;color:#fff;font-size:17px;padding:0 10px}
  .file{display:block;margin-top:6px;padding:26px 14px;border:1px dashed #6b6580;border-radius:12px;text-align:center;color:#cac4d0}
  .file input{display:none}
  .hint{font-size:12px;color:#8a90a3;margin-top:6px}
</style>
</head>
<body>
<main id="app">
  <div class="brand"><span class="dot"></span> GLOBAL IPTV</div>
  <h1 id="t-title"></h1>
  <p class="muted" id="t-intro"></p>
  <form id="f" autocomplete="on">
    <label for="u" id="t-user"></label>
    <input id="u" name="username" autocomplete="username" autocapitalize="none" spellcheck="false" required>
    <label for="pw" id="t-pass"></label>
    <div class="field pw">
      <input id="pw" name="password" type="password" autocomplete="current-password" required>
      <button type="button" class="eye" id="eye" aria-label="">&#128065;</button>
    </div>
    <details id="adv">
      <summary id="t-adv"></summary>
      <label for="s" id="t-server"></label>
      <input id="s" name="server" type="url" inputmode="url" autocapitalize="none" spellcheck="false">
      <label for="n" id="t-name"></label>
      <input id="n" name="name" maxlength="80">
    </details>
  </form>
  <form id="fs" class="hide">
    <label class="file" id="pick"><span id="t-pick"></span><br><b id="fname"></b><input id="file" type="file" accept=".srt,.vtt,.zip,.ass,.ssa,.sub,text/plain,application/zip"></label>
  </form>
  <form id="fk" class="hide" autocomplete="off">
    <label for="kos">OpenSubtitles API key</label>
    <input id="kos" autocapitalize="none" spellcheck="false" maxlength="300">
    <label for="ksd">SubDL API key</label>
    <input id="ksd" autocapitalize="none" spellcheck="false" maxlength="300">
    <label for="keng" id="t-eng"></label>
    <select id="keng"><option value="gemini">Gemini (Google)</option><option value="groq">Groq</option></select>
    <label for="kai" id="t-ai"></label>
    <input id="kai" autocapitalize="none" spellcheck="false" maxlength="300">
    <div class="hint" id="t-khint"></div>
  </form>
  <button class="send" id="go" type="button"></button>
  <div class="msg" id="msg"></div>
  <p class="note" id="t-note"></p>
</main>
<script>
(function () {
  var T = {
    pt: { title: 'Entrar na TV', intro: 'Escreva os dados da sua conta. Vão cifrados diretamente para a TV.', user: 'Utilizador', pass: 'Palavra-passe', adv: 'Opções avançadas', server: 'Servidor', name: 'Nome da fonte (opcional)', send: 'Enviar para a TV', sending: 'A enviar…', done: 'Pronto! Veja a TV: a conta está a ser ligada.', missing: 'Preencha o utilizador, a palavra-passe e o servidor.', expired: 'Este código expirou ou já foi usado. Na TV, abra de novo "Entrar com o telemóvel".', bad: 'Ligação incompleta. Leia de novo o QR da TV.', net: 'Sem ligação. Verifique a internet e tente de novo.', show: 'Mostrar palavra-passe', note: 'Os dados são cifrados neste telemóvel com uma chave que só a TV conhece. O serviço intermédio apaga tudo ao fim de 10 minutos.', subTitle: 'Enviar legenda para a TV', subIntro: 'Escolha o ficheiro de legenda (.srt, .vtt ou .zip). Vai cifrado diretamente para a TV.', pick: 'Toque para escolher o ficheiro', noFile: 'Escolha primeiro um ficheiro de legenda.', big: 'Ficheiro demasiado grande (máximo 700 KB). Use o .srt em vez do vídeo ou de um .zip grande.', subDone: 'Pronto! A legenda já está na TV.', keysTitle: 'Chaves das legendas', keysIntro: 'Cole aqui as chaves (só as que tiver). Vão cifradas diretamente para a TV.', eng: 'Motor de tradução (IA)', ai: 'Chave da IA', khint: 'Chaves grátis: opensubtitles.com/consumers, subdl.com/panel/api, aistudio.google.com (Gemini) ou console.groq.com (Groq).', noKeys: 'Cole pelo menos uma chave.', keysDone: 'Pronto! As chaves ficaram guardadas na TV.' },
    en: { title: 'Sign in on the TV', intro: 'Type your account details. They go encrypted straight to the TV.', user: 'Username', pass: 'Password', adv: 'Advanced options', server: 'Server', name: 'Source name (optional)', send: 'Send to the TV', sending: 'Sending…', done: 'Done! Look at the TV: the account is being connected.', missing: 'Fill in the username, password and server.', expired: 'This code has expired or was already used. On the TV, open "Sign in with phone" again.', bad: 'Incomplete link. Scan the TV QR code again.', net: 'No connection. Check the internet and try again.', show: 'Show password', note: 'Your details are encrypted on this phone with a key only the TV knows. The relay deletes everything after 10 minutes.', subTitle: 'Send a subtitle to the TV', subIntro: 'Pick the subtitle file (.srt, .vtt or .zip). It goes encrypted straight to the TV.', pick: 'Tap to choose the file', noFile: 'Choose a subtitle file first.', big: 'File too large (700 KB max). Use the .srt, not the video or a large .zip.', subDone: 'Done! The subtitle is on the TV.', keysTitle: 'Subtitle keys', keysIntro: 'Paste the keys here (only the ones you have). They go encrypted straight to the TV.', eng: 'Translation engine (AI)', ai: 'AI key', khint: 'Free keys: opensubtitles.com/consumers, subdl.com/panel/api, aistudio.google.com (Gemini) or console.groq.com (Groq).', noKeys: 'Paste at least one key.', keysDone: 'Done! The keys are saved on the TV.' }
  };
  var h = {};
  location.hash.replace(/^#/, '').split('&').forEach(function (kv) {
    var i = kv.indexOf('=');
    if (i > 0) h[kv.slice(0, i)] = decodeURIComponent(kv.slice(i + 1));
  });
  var L = T[h.l === 'en' ? 'en' : 'pt'];
  document.documentElement.lang = h.l === 'en' ? 'en' : 'pt';
  function $(id) { return document.getElementById(id); }
  ['title', 'intro', 'user', 'pass', 'adv', 'server', 'name', 'note'].forEach(function (k) { $('t-' + k).textContent = L[k]; });
  var mode = h.m === 'sub' || h.m === 'keys' ? h.m : 'login';
  ['pick', 'eng', 'ai', 'khint'].forEach(function (k) { $('t-' + k).textContent = L[k]; });
  if (mode !== 'login') {
    $('f').className = 'hide';
    $(mode === 'sub' ? 'fs' : 'fk').className = '';
    $('t-title').textContent = mode === 'sub' ? L.subTitle : L.keysTitle;
    $('t-intro').textContent = mode === 'sub' ? L.subIntro : L.keysIntro;
    document.title = 'GLOBAL IPTV · ' + (mode === 'sub' ? L.subTitle : L.keysTitle);
  }
  $('go').textContent = L.send;
  $('eye').setAttribute('aria-label', L.show);
  $('s').value = h.s || '';
  if (!h.s) $('adv').open = true;
  // Tira a chave da barra de endereço (fica só na memória desta página).
  try { history.replaceState(null, '', location.pathname); } catch (e) {}
  var msg = $('msg');
  function say(text, cls) { msg.textContent = text; msg.className = 'msg ' + (cls || ''); }
  $('eye').onclick = function () { var p = $('pw'); p.type = p.type === 'password' ? 'text' : 'password'; };

  function b64u(bytes) {
    var s = ''; for (var i = 0; i < bytes.length; i++) s += String.fromCharCode(bytes[i]);
    return btoa(s).replace(/\\+/g, '-').replace(/\\//g, '_').replace(/=+$/, '');
  }
  function unb64u(s) {
    s = s.replace(/-/g, '+').replace(/_/g, '/'); while (s.length % 4) s += '=';
    var bin = atob(s), out = new Uint8Array(bin.length);
    for (var i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out;
  }
  var valid = /^[A-Za-z0-9_-]{16,64}$/.test(h.p || '') && /^[A-Za-z0-9_-]{43}$/.test(h.k || '') && window.crypto && crypto.subtle;
  if (!valid) { say(L.bad, 'err'); $('go').disabled = true; return; }
  fetch('/api/pair/' + h.p + '/status', { cache: 'no-store' }).then(function (r) {
    if (r.status === 404) { say(L.expired, 'err'); $('go').disabled = true; }
  }).catch(function () {});

  var chosen = null;
  $('file').onchange = function () {
    var f = this.files && this.files[0];
    chosen = null; $('fname').textContent = f ? f.name : '';
    if (!f) return;
    if (f.size > 700 * 1024) { say(L.big, 'err'); return; }
    say('');
    var r = new FileReader();
    r.onload = function () {
      var bytes = new Uint8Array(r.result), s = '';
      for (var i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
      chosen = { kind: 'sub', name: f.name.slice(0, 200), data: btoa(s) };
    };
    r.onerror = function () { say(L.net, 'err'); };
    r.readAsArrayBuffer(f);
  };

  function collect() {
    if (mode === 'sub') {
      if (!chosen) { say($('fname').textContent ? L.big : L.noFile, 'err'); return null; }
      return chosen;
    }
    if (mode === 'keys') {
      var k = { kind: 'keys', opensubtitles: $('kos').value.trim(), subdl: $('ksd').value.trim(), aiEngine: $('keng').value, aiKey: $('kai').value.trim() };
      if (!k.opensubtitles && !k.subdl && !k.aiKey) { say(L.noKeys, 'err'); return null; }
      return k;
    }
    var data = { server: $('s').value.trim(), username: $('u').value.trim(), password: $('pw').value, name: $('n').value.trim() };
    if (!data.server || !data.username || !data.password) { $('adv').open = !data.server; say(L.missing, 'err'); return null; }
    return data;
  }

  $('f').onsubmit = function (e) { e.preventDefault(); send(); };
  $('go').onclick = send;
  function send() {
    var data = collect();
    if (!data) return;
    $('go').disabled = true; say(L.sending);
    var iv = crypto.getRandomValues(new Uint8Array(12));
    crypto.subtle.importKey('raw', unb64u(h.k), { name: 'AES-GCM' }, false, ['encrypt']).then(function (key) {
      return crypto.subtle.encrypt({ name: 'AES-GCM', iv: iv }, key, new TextEncoder().encode(JSON.stringify(data)));
    }).then(function (ct) {
      return fetch('/api/pair/' + h.p, { method: 'PUT', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ iv: b64u(iv), ct: b64u(new Uint8Array(ct)) }) });
    }).then(function (r) {
      if (r.status === 204) {
        $('pw').value = ''; $('kai').value = ''; $('kos').value = ''; $('ksd').value = '';
        $('app').innerHTML = '<div class="done"><div class="big">&#10003;</div><h1></h1></div>';
        document.querySelector('.done h1').textContent = mode === 'sub' ? L.subDone : mode === 'keys' ? L.keysDone : L.done;
      } else if (r.status === 404 || r.status === 409) { say(L.expired, 'err'); }
      else { $('go').disabled = false; say(L.net, 'err'); }
    }).catch(function () { $('go').disabled = false; say(L.net, 'err'); });
  }
})();
</script>
</body>
</html>`;
