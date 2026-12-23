// Gera dist/loader.js: o carregador que fica no pacote da TV e vai buscar
// as versões novas (ver src/updater/loader.ts).
// Chave pública: platform/update-key.pub (base64, 32 bytes). Sem ela, não há atualizações.
// Endereço do manifesto: TV_UPDATE_URL ou o ramo tv-updates no GitHub.
import { build as esbuild } from 'esbuild';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { build, commit } from './build-info.mjs';

const root = new URL('..', import.meta.url).pathname;
const { version } = JSON.parse(readFileSync(join(root, 'package.json'), 'utf8'));
const keyFile = process.env.TV_UPDATE_PUB ?? join(root, 'platform/update-key.pub');
const key = existsSync(keyFile) ? readFileSync(keyFile, 'utf8').trim() : '';
const url = process.env.TV_UPDATE_URL ?? 'https://raw.githubusercontent.com/Harrydevcod/global-iptv/tv-updates/tizen/manifest.json';

await esbuild({
  entryPoints: [join(root, 'src/updater/loader.ts')],
  outfile: join(root, 'dist/loader.js'),
  bundle: true,
  format: 'iife',
  target: 'chrome68',
  minify: true,
  legalComments: 'none',
  define: {
    __UPDATE_URL__: JSON.stringify(url),
    // Canal de quem instala: estável (clientes) por defeito; TV_CHANNEL=beta para a TV de testes.
    __UPDATE_CHANNEL__: JSON.stringify(process.env.TV_CHANNEL === 'beta' ? 'beta' : 'stable'),
    __UPDATE_KEY__: JSON.stringify(key),
    __BUILD__: String(build),
    __APP_VERSION__: JSON.stringify(version),
    __COMMIT__: JSON.stringify(commit),
  },
});
console.log(`loader.js: versão ${version} n.º ${build} (${commit})${key ? '' : ' — SEM chave, atualizações desligadas'}`);
