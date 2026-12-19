// Servidor Xtream falso para testar no PC sem conta real.
// node tools/mock-xtream.mjs [porta] [video.ts]  → utilizador "teste", palavra-passe "teste".
import { createServer } from 'node:http';
import { createReadStream, existsSync } from 'node:fs';

const port = Number(process.argv[2] ?? 8089);
const video = process.argv[3];
const cats = [
  { category_id: '1', category_name: 'Cabo Verde' },
  { category_id: '2', category_name: 'Portugal' },
  { category_id: '3', category_name: 'Desporto' },
];
const names = ['RTC', 'TCV Internacional', 'Record CV', 'RTP África', 'RTP 1', 'SIC', 'TVI', 'Sport TV 1', 'Sport TV 2', 'Eleven 1'];
const streams = Array.from({ length: 300 }, (_, i) => ({
  num: i + 1,
  name: i < names.length ? names[i] : `Canal de teste ${i + 1}`,
  stream_id: 1000 + i,
  stream_icon: '',
  category_id: String((i % 3) + 1),
  epg_channel_id: '',
  tv_archive: i % 4 === 0 ? 1 : 0,
}));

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
    } else body = [];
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
