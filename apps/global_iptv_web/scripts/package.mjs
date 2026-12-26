// Prepara a pasta da app Samsung (build/tizen) a partir do dist/ e cria um
// .zip para descarregar do GitHub Actions. A assinatura e a instalação são
// feitas no PC com o Tizen Studio (tools/instalar-samsung.ps1), porque o
// certificado Samsung está ligado à TV (DUID) e à conta Samsung.
import { cpSync, createWriteStream, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import archiver from 'archiver';

const root = new URL('..', import.meta.url).pathname;
const { version } = JSON.parse(readFileSync(join(root, 'package.json'), 'utf8'));
const dist = join(root, 'dist');
if (!existsSync(join(dist, 'index.html'))) throw new Error('Falta o dist/: corra primeiro npm run build');

const out = join(root, 'build', 'tizen');
rmSync(join(root, 'build'), { recursive: true, force: true });
mkdirSync(out, { recursive: true });
cpSync(dist, out, { recursive: true });

// webapis.js dá o AVPlay e os dados da TV. Só existe dentro da Samsung.
// loader.js escolhe entre o app.js do pacote e a última versão descarregada
// (atualização automática, ver src/updater/loader.ts).
if (!existsSync(join(out, 'loader.js'))) throw new Error('Falta o dist/loader.js: corra npm run build');
const html = readFileSync(join(out, 'index.html'), 'utf8').replace(
  '<script defer src="./app.js"></script>',
  '<script src="$WEBAPIS/webapis/webapis.js"></script>\n    <script defer src="./loader.js"></script>',
);
if (!html.includes('loader.js')) throw new Error('index.html inesperado: não encontrei o app.js');
writeFileSync(join(out, 'index.html'), html);
writeFileSync(join(out, 'config.xml'), readFileSync(join(root, 'platform/tizen/config.xml'), 'utf8').replace('__VERSION__', version));
cpSync(join(root, 'platform/tizen/icon.png'), join(out, 'icon.png'));

const zipPath = join(root, 'build', `GlobalIPTV-tizen-${version}.zip`);
const zip = archiver('zip', { zlib: { level: 9 } });
const done = new Promise((ok, fail) => {
  zip.on('error', fail);
  zip.on('close', ok);
});
const stream = createWriteStream(zipPath);
stream.on('close', () => undefined);
zip.pipe(stream);
zip.directory(out, 'tizen');
zip.file(join(root, 'tools/instalar-samsung.ps1'), { name: 'instalar-samsung.ps1' });
await zip.finalize();
await new Promise((ok) => stream.on('close', ok));
await done.catch(() => undefined);
console.log(`Pronto: build/tizen e ${zipPath.replace(root, '')}`);

// LG webOS: a mesma app (o app.js deteta a plataforma). Sem webapis.js.
// O .ipk sai com o ares-package (@webos-tools/cli) quando está instalado;
// sem ele fica só a pasta build/webos (o PC pode empacotar com ares-package).
const lg = join(root, 'build', 'webos');
mkdirSync(lg, { recursive: true });
cpSync(dist, lg, { recursive: true });
writeFileSync(join(lg, 'index.html'), readFileSync(join(dist, 'index.html'), 'utf8').replace('<script defer src="./app.js"></script>', '<script defer src="./loader.js"></script>'));
writeFileSync(join(lg, 'appinfo.json'), readFileSync(join(root, 'platform/webos/appinfo.json'), 'utf8').replace('__VERSION__', version));
for (const f of ['icon.png', 'largeIcon.png']) cpSync(join(root, 'platform/webos', f), join(lg, f));
const { execFileSync } = await import('node:child_process');
try {
  execFileSync('ares-package', ['--no-minify', '-o', join(root, 'build'), lg], { stdio: 'inherit' });
  const { readdirSync } = await import('node:fs');
  const ipk = readdirSync(join(root, 'build')).find((f) => f.endsWith('.ipk'));
  const lgZip = archiver('zip', { zlib: { level: 9 } });
  const lgOut = createWriteStream(join(root, 'build', `GlobalIPTV-webos-${version}.zip`));
  lgZip.pipe(lgOut);
  if (ipk) lgZip.file(join(root, 'build', ipk), { name: ipk });
  lgZip.file(join(root, 'tools/instalar-lg.ps1'), { name: 'instalar-lg.ps1' });
  await lgZip.finalize();
  await new Promise((ok) => lgOut.on('close', ok));
  console.log(`Pronto: pacote LG ${ipk} e build/GlobalIPTV-webos-${version}.zip`);
} catch {
  console.log('ares-package não está instalado: ficou só build/webos (npm i -g @webos-tools/cli para gerar o .ipk).');
}
