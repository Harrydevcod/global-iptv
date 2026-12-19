// Servidor Xtream falso para testar no PC sem conta real.
// node tools/mock-xtream.mjs [porta] [video.ts]  → utilizador "teste", palavra-passe "teste".
import { createServer } from 'node:http';
import { createReadStream, existsSync } from 'node:fs';

const port = Number(process.argv[2] ?? 8089);
const video = process.argv[3];
const cats = [
  { category_id: '1', category_name: 'CV | Generalistas' },
  { category_id: '2', category_name: 'PT | Generalistas' },
  { category_id: '3', category_name: 'PT | Desporto' },
  { category_id: '4', category_name: 'BR | Notícias' },
  { category_id: '5', category_name: 'FR | Kids' },
  { category_id: '6', category_name: 'UK | Sports' },
];
const named = [
  ['RTC', '1'], ['TCV', '1'], ['Record CV', '1'], ['RTP 1', '2'], ['SIC', '2'], ['TVI', '2'], ['RTP África', '2'],
  ['Sport TV 1 HD', '3'], ['Sport TV 2 FHD', '3'], ['Eleven 1 4K', '3'], ['Globo News', '4'], ['Gulli', '5'], ['Sky Sports Main Event HD', '6'],
];
const streams = Array.from({ length: 300 }, (_, i) => ({
  num: i + 1,
  name: i < named.length ? named[i][0] : `Canal de teste ${i + 1}`,
  stream_id: 1000 + i,
  stream_icon: '',
  category_id: i < named.length ? named[i][1] : String((i % 6) + 1),
  epg_channel_id: '',
  tv_archive: i % 4 === 0 ? 1 : 0,
}));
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

createServer((req, res) => {
  const url = new URL(req.url, 'http://x');
  if (url.pathname.endsWith('/player_api.php')) {
    const ok = url.searchParams.get('username') === 'teste' && url.searchParams.get('password') === 'teste';
    const action = url.searchParams.get('action');
    let body;
    if (!action) body = { user_info: { auth: ok ? 1 : 0, status: 'Active', exp_date: '1900000000', max_connections: '1' } };
    else if (!ok) body = [];
    else if (action === 'get_live_categories') body = cats;
    else if (action === 'get_live_streams') {
      const c = url.searchParams.get('category_id');
      body = c ? streams.filter((s) => s.category_id === c) : streams;
    } else if (action === 'get_short_epg') body = shortEpg(url.searchParams.get('stream_id'));
    else body = [];
    res.setHeader('content-type', 'application/json');
    res.setHeader('access-control-allow-origin', '*');
    return res.end(JSON.stringify(body));
  }
  if (url.pathname.startsWith('/live/') && video && existsSync(video)) {
    res.setHeader('content-type', 'video/mp2t');
    res.setHeader('access-control-allow-origin', '*');
    return createReadStream(video).pipe(res);
  }
  res.statusCode = 404;
  res.end();
}).listen(port, () => console.log(`Xtream falso em http://localhost:${port} (teste/teste)`));
