import { defineConfig, type Plugin } from 'vite';
import react from '@vitejs/plugin-react';
import { Readable } from 'node:stream';

// As TVs abrem a app a partir de file://, onde <script type="module"> não
// corre. Por isso o build sai num só ficheiro IIFE, carregado com defer.
function classicScript(): Plugin {
  return {
    name: 'classic-script',
    apply: 'build',
    enforce: 'post',
    transformIndexHtml(html) {
      return html
        .replace(/<script type="module" crossorigin src="([^"]+)"><\/script>/, '<script defer src="$1"></script>')
        .replace(/ crossorigin/g, '');
    },
  };
}

// Só no PC (npm run dev): o browser bloqueia pedidos a outro servidor (CORS).
// /__proxy?url=... busca o endereço do lado do Node. Nas TVs não é preciso.
function devProxy(): Plugin {
  return {
    name: 'dev-proxy',
    apply: 'serve',
    configureServer(server) {
      server.middlewares.use('/__proxy', async (req, res) => {
        try {
          const target = new URL(req.url ?? '', 'http://x').searchParams.get('url');
          if (!target || !/^https?:\/\//.test(target)) throw new Error('url inválido');
          // Range: para andar para a frente/trás nos filmes.
          const range = req.headers.range;
          const upstream = await fetch(target, { redirect: 'follow', headers: range ? { range } : {} });
          // Listas HLS: os endereços relativos passam também pelo proxy.
          if (/\.m3u8(\?|$)/.test(new URL(upstream.url).pathname + new URL(upstream.url).search) || /mpegurl/i.test(upstream.headers.get('content-type') ?? '')) {
            const base = upstream.url;
            const wrap = (u: string) => `/__proxy?url=${encodeURIComponent(new URL(u, base).toString())}`;
            const raw = await upstream.text();
            // Listas M3U de canais (sem #EXT-X-) seguem tal como vieram.
            if (!/#EXT-X-/.test(raw)) {
              res.statusCode = upstream.status;
              res.setHeader('access-control-allow-origin', '*');
              return res.end(raw);
            }
            const text = raw
              .split('\n')
              .map((l) => (l && !l.startsWith('#') ? wrap(l.trim()) : l.replace(/URI="([^"]+)"/g, (_m, u: string) => `URI="${wrap(u)}"`)))
              .join('\n');
            res.statusCode = upstream.status;
            res.setHeader('content-type', 'application/vnd.apple.mpegurl');
            res.setHeader('access-control-allow-origin', '*');
            return res.end(text);
          }
          res.statusCode = upstream.status;
          for (const h of ['content-type', 'content-length', 'content-range', 'accept-ranges']) {
            const v = upstream.headers.get(h);
            if (v) res.setHeader(h, v);
          }
          res.setHeader('access-control-allow-origin', '*');
          if (!upstream.body) return res.end();
          const stream = Readable.fromWeb(upstream.body as never);
          req.on('close', () => stream.destroy());
          stream.pipe(res);
        } catch (e) {
          res.statusCode = 502;
          res.end(String(e));
        }
      });
    },
  };
}

export default defineConfig({
  base: './',
  define: { __APP_VERSION__: JSON.stringify(process.env.npm_package_version ?? '0.0.0') },
  plugins: [react(), classicScript(), devProxy()],
  build: {
    target: 'chrome68',
    cssTarget: 'chrome68',
    // Só as letras Archivo vão embutidas (o resto continua ficheiro à parte).
    assetsInlineLimit: (file: string) => /archivo-latin-\d+-normal\.woff2$/.test(file),
    modulePreload: false,
    rollupOptions: {
      output: {
        format: 'iife',
        inlineDynamicImports: true,
        entryFileNames: 'app.js',
        assetFileNames: '[name][extname]',
      },
    },
  },
  test: { environment: 'node' },
} as never);
