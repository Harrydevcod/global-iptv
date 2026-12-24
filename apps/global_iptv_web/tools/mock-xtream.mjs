// Servidor Xtream falso para testar no PC sem conta real.
// node tools/mock-xtream.mjs [porta] [video.ts]  → utilizador "teste", palavra-passe "teste".
import { createServer } from 'node:http';
import { createReadStream, existsSync, statSync } from 'node:fs';

const port = Number(process.argv[2] ?? 8089);
const video = process.argv[3];
// Ficheiro .mp4 para filmes e episódios (opcional).
const movieFile = process.argv[4];
const cats = [
  { category_id: '1', category_name: 'CV | Generalistas' },
  { category_id: '2', category_name: 'PT | Generalistas' },
  { category_id: '3', category_name: 'PT | Desporto' },
  { category_id: '4', category_name: 'BR | Notícias' },
  { category_id: '5', category_name: 'FR | Kids' },
  { category_id: '6', category_name: 'UK | Sports' },
  { category_id: '7', category_name: 'XXX | Adultos' },
];
const named = [
  ['RTC', '1'], ['TCV', '1'], ['Record CV', '1'], ['RTP 1', '2'], ['SIC', '2'], ['TVI', '2'], ['RTP África', '2'],
  ['Sport TV 1 HD', '3'], ['Sport TV 2 FHD', '3'], ['Eleven 1 4K', '3'], ['Globo News', '4'], ['Gulli', '5'], ['Sky Sports Main Event HD', '6'], ['Canal Adulto', '7'],
];
const streams = Array.from({ length: 300 }, (_, i) => ({
  num: i + 1,
  name: i < named.length ? named[i][0] : `Canal de teste ${i + 1}`,
  stream_id: 1000 + i,
  stream_icon: '',
  category_id: i < named.length ? named[i][1] : String((i % 6) + 1),
  epg_channel_id: '',
  tv_archive: i % 4 === 0 ? 1 : 0,
  tv_archive_duration: i % 4 === 0 ? '3' : '0',
}));
const titles = ['Fogo Lento', 'O Último Voo', 'Mar Alto', 'Cidade Velha', 'Morabeza', 'Sodade', 'Ilha do Fogo', 'Noite de Lua', 'Caminho de Pedra', 'Vento Leste'];
const vodCats = [
  { category_id: '11', category_name: 'PT | Filmes Portugueses' },
  { category_id: '12', category_name: 'BR | Filmes Brasileiros' },
  { category_id: '13', category_name: 'Ação' },
  { category_id: '14', category_name: 'FR | Comédie' },
];
// MOCK_VOD_CATS=n: mais n categorias (testar muitas filas em Filmes).
for (let c = 0; c < Number(process.env.MOCK_VOD_CATS || 0); c++) vodCats.push({ category_id: String(100 + c), category_name: `Género ${c + 1}` });
const movies = Array.from({ length: Math.max(60, vodCats.length * 12) }, (_, i) => ({
  stream_id: 5000 + i,
  name: `${titles[i % titles.length]}${i >= titles.length ? ' ' + (Math.floor(i / titles.length) + 1) : ''} (${2010 + (i % 15)})`,
  stream_icon: '',
  rating: String((5 + (i * 37) % 50 / 10).toFixed(1)),
  added: String(1760000000 + i * 86400),
  category_id: vodCats[i % vodCats.length].category_id,
  // MOCK_HLS_DIR: o 1.º filme passa a HLS com 2 áudios e legendas (testar o painel de opções).
  container_extension: i === 0 && process.env.MOCK_HLS_DIR ? 'm3u8' : 'mp4',
}));
const seriesCats = [
  { category_id: '21', category_name: 'BR | Novelas' },
  { category_id: '22', category_name: 'PT | Séries' },
  { category_id: '23', category_name: 'Kids' },
];
const series = Array.from({ length: 20 }, (_, i) => ({
  series_id: 7000 + i,
  name: `${titles[(i + 3) % titles.length]} — a série`,
  cover: '',
  rating: String((6 + (i * 13) % 40 / 10).toFixed(1)),
  last_modified: String(1760000000 + i * 3600),
  category_id: seriesCats[i % seriesCats.length].category_id,
  year: String(2015 + (i % 10)),
}));
const info = (name, plot) => ({
  info: { name, plot, cast: 'Ana Lopes, João Tavares', director: 'Maria Fonseca', genre: 'Drama', releasedate: '2021-05-01', duration_secs: 5880, rating: '7.4' },
});
function seriesInfo(id) {
  const s = series.find((x) => String(x.series_id) === String(id));
  const eps = {};
  for (const season of [1, 2]) {
    eps[season] = Array.from({ length: 6 }, (_, k) => ({
      id: String(90000 + Number(id) * 20 + season * 10 + k),
      episode_num: k + 1,
      title: `${s ? s.name : 'Série'} - T${season}E${k + 1}`,
      container_extension: 'mp4',
      info: { plot: `Episódio ${k + 1} da temporada ${season}.`, movie_image: '' },
    }));
  }
  return { ...info(s ? s.name : 'Série', 'Uma família da Praia enfrenta segredos antigos.'), episodes: eps };
}
const b64 = (t) => Buffer.from(t, 'utf8').toString('base64');
const shows = ['Jornal da Tarde', 'Futebol: Benfica x Porto', 'Telenovela', 'Documentário', 'Notícias', 'Desenhos animados'];
function shortEpg(id) {
  const now = Math.floor(Date.now() / 1000);
  const start = now - (now % 3600) - 1800;
  return {
    epg_listings: [0, 1, 2].map((k) => ({
      title: b64(shows[(Number(id) + k) % shows.length]),
      description: b64(''),
      start_timestamp: String(start + k * 3600),
      stop_timestamp: String(start + (k + 1) * 3600),
    })),
  };
}

// Dia inteiro (12 h para trás, 6 h para a frente), para o "Ver de novo".
function dayEpg(id) {
  const now = Math.floor(Date.now() / 1000);
  const start = now - (now % 3600) - 12 * 3600;
  return {
    epg_listings: Array.from({ length: 18 }, (_, k) => ({
      title: b64(shows[(Number(id) + k) % shows.length]),
      description: b64(''),
      start_timestamp: String(start + k * 3600),
      stop_timestamp: String(start + (k + 1) * 3600),
      has_archive: Number(id) % 4 === 0 ? 1 : 0,
    })),
  };
}

createServer((req, res) => {
  const url = new URL(req.url, 'http://x');
  if (url.pathname.endsWith('/player_api.php')) {
    const ok = url.searchParams.get('username') === 'teste' && url.searchParams.get('password') === 'teste';
    const action = url.searchParams.get('action');
    let body;
    if (!action) {
      // Servidor numa hora "local" 1 h à frente de UTC, como muitos fornecedores.
      const t = new Date(Date.now() + 3600000).toISOString().slice(0, 19).replace('T', ' ');
      body = { user_info: { auth: ok ? 1 : 0, status: 'Active', exp_date: process.env.MOCK_EXP_DAYS ? String(Math.floor(Date.now() / 1000) + Number(process.env.MOCK_EXP_DAYS) * 86400) : '1900000000', max_connections: '1' }, server_info: { time_now: t, timestamp_now: Math.floor(Date.now() / 1000) } };
    }
    else if (!ok) body = [];
    else if (action === 'get_live_categories') body = cats;
    else if (action === 'get_live_streams') {
      const c = url.searchParams.get('category_id');
      body = c ? streams.filter((s) => s.category_id === c) : streams;
    } else if (action === 'get_short_epg') body = shortEpg(url.searchParams.get('stream_id'));
    else if (action === 'get_simple_data_table') body = dayEpg(url.searchParams.get('stream_id'));
    else if (action === 'get_vod_categories') body = vodCats;
    else if (action === 'get_vod_streams') body = movies;
    else if (action === 'get_series_categories') body = seriesCats;
    else if (action === 'get_series') body = series;
    else if (action === 'get_vod_info') {
      const m = movies.find((x) => String(x.stream_id) === url.searchParams.get('vod_id'));
      body = info(m ? m.name : 'Filme', 'Um piloto cabo-verdiano tenta regressar a casa antes da tempestade.');
    } else if (action === 'get_series_info') body = seriesInfo(url.searchParams.get('series_id'));
    else body = [];
    res.setHeader('content-type', 'application/json');
    res.setHeader('access-control-allow-origin', '*');
    return res.end(JSON.stringify(body));
  }
  if (url.pathname === '/xmltv.php') {
    // Guia XMLTV: os 20 primeiros canais, programas de 1 h de -3 h a +12 h; ligados pelo nome.
    const pad = (n) => String(n).padStart(2, '0');
    const fmt = (d) => `${d.getUTCFullYear()}${pad(d.getUTCMonth() + 1)}${pad(d.getUTCDate())}${pad(d.getUTCHours())}0000 +0000`;
    const base = new Date(); base.setUTCMinutes(0, 0, 0);
    const shows = ['Telejornal XML', 'Futebol: Mindelense x Académica', 'Novela Morabeza', 'Documentário Fogo', 'Cinema da Noite'];
    const out = ['<?xml version="1.0" encoding="UTF-8"?>', '<tv>'];
    streams.slice(0, 20).forEach((c) => out.push(`<channel id="x${c.stream_id}"><display-name>${c.name.replace(/&/g, '&amp;')}</display-name></channel>`));
    streams.slice(0, 20).forEach((c, k) => {
      for (let h = -3; h < 12; h++) {
        const st = new Date(base.getTime() + h * 3600000);
        out.push(`<programme start="${fmt(st)}" stop="${fmt(new Date(st.getTime() + 3600000))}" channel="x${c.stream_id}"><title>${shows[(h + 3 + k) % shows.length]}</title><desc>Do guia XMLTV.</desc></programme>`);
      }
    });
    out.push('</tv>');
    res.setHeader('access-control-allow-origin', '*');
    res.setHeader('content-type', 'application/xml');
    return res.end(out.join('\n'));
  }
  if (url.pathname === '/lista.m3u') {
    const host = `http://${req.headers.host}`;
    const lines = ['#EXTM3U'];
    streams.slice(0, 20).forEach((c) => lines.push(`#EXTINF:-1 tvg-id="" tvg-logo="" group-title="${c.category_id === '1' ? 'Cabo Verde' : 'Portugal'}",${c.name}`, `${host}/live/x/y/${c.stream_id}.ts`));
    movies.slice(0, 10).forEach((m) => lines.push(`#EXTINF:-1 group-title="Filmes",${m.name}`, `${host}/movie/x/y/${m.stream_id}.mp4`));
    ['S01E01', 'S01E02', 'S02E01'].forEach((e, k) => lines.push(`#EXTINF:-1 group-title="Séries",Morabeza ${e}`, `${host}/series/x/y/${700 + k}.mp4`));
    res.setHeader('access-control-allow-origin', '*');
    res.setHeader('content-type', 'audio/x-mpegurl');
    return res.end(lines.join('\n'));
  }
  if (url.pathname.startsWith('/timeshift/')) console.log('timeshift', url.pathname.split('/').slice(4).join('/'));
  if ((url.pathname.startsWith('/live/') || url.pathname.startsWith('/timeshift/')) && video && existsSync(video)) {
    res.setHeader('content-type', 'video/mp2t');
    res.setHeader('access-control-allow-origin', '*');
    return createReadStream(video).pipe(res);
  }
  const hlsDir = process.env.MOCK_HLS_DIR;
  if (hlsDir && url.pathname.startsWith('/movie/')) {
    const name = url.pathname.split('/').pop() ?? '';
    const file = `${hlsDir}/${name === '5000.m3u8' ? 'master.m3u8' : name}`;
    if (/^[\w.-]+$/.test(name) && existsSync(file)) {
      res.setHeader('access-control-allow-origin', '*');
      res.setHeader('content-type', name.endsWith('.m3u8') ? 'application/vnd.apple.mpegurl' : name.endsWith('.vtt') ? 'text/vtt' : 'video/mp2t');
      return createReadStream(file).pipe(res);
    }
  }
  if ((url.pathname.startsWith('/movie/') || url.pathname.startsWith('/series/')) && movieFile && existsSync(movieFile)) {
    const size = statSync(movieFile).size;
    res.setHeader('content-type', 'video/mp4');
    res.setHeader('accept-ranges', 'bytes');
    res.setHeader('access-control-allow-origin', '*');
    const m = /bytes=(\d*)-(\d*)/.exec(req.headers.range ?? '');
    if (m) {
      const start = m[1] ? Number(m[1]) : 0;
      const end = m[2] ? Number(m[2]) : size - 1;
      res.statusCode = 206;
      res.setHeader('content-range', `bytes ${start}-${end}/${size}`);
      res.setHeader('content-length', String(end - start + 1));
      return createReadStream(movieFile, { start, end }).pipe(res);
    }
    res.setHeader('content-length', String(size));
    return createReadStream(movieFile).pipe(res);
  }
  res.statusCode = 404;
  res.end();
}).listen(port, () => console.log(`Xtream falso em http://localhost:${port} (teste/teste)`));
