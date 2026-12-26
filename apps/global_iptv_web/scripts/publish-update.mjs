// Assina o dist/app.js e prepara a pasta que o CI publica no ramo tv-updates:
//   <saída>/tizen/manifest.json e <saída>/tizen/app-<n.º>.js
// Chave privada: TV_UPDATE_KEY (base64 da semente Ed25519 de 32 bytes), só no
// segredo do GitHub. Uso: node scripts/publish-update.mjs <pasta de saída>
import { createPrivateKey, createPublicKey, sign } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { build, commit } from './build-info.mjs';

const root = new URL('..', import.meta.url).pathname;
// Canal: beta (tizen/) ou estável (tizen/stable/), por TV_CHANNEL.
const stable = process.env.TV_CHANNEL === 'stable';
const out = join(resolve(process.argv[2] ?? join(root, 'build/update')), 'tizen', stable ? 'stable' : '');
const seed = Buffer.from(process.env.TV_UPDATE_KEY ?? '', 'base64');
if (seed.length !== 32) throw new Error('TV_UPDATE_KEY em falta ou inválida');
if (!build) throw new Error('Sem número de versão (GIPTV_BUILD ou git)');

const { version } = JSON.parse(readFileSync(join(root, 'package.json'), 'utf8'));
// PKCS#8 de uma chave Ed25519 = prefixo fixo + semente.
const key = createPrivateKey({ key: Buffer.concat([Buffer.from('302e020100300506032b657004220420', 'hex'), seed]), format: 'der', type: 'pkcs8' });
const pub = createPublicKey(key).export({ format: 'der', type: 'spki' }).subarray(-32).toString('base64');
const expected = readFileSync(process.env.TV_UPDATE_PUB ?? join(root, 'platform/update-key.pub'), 'utf8').trim();
if (pub !== expected) throw new Error('TV_UPDATE_KEY não corresponde a platform/update-key.pub');

const code = readFileSync(join(root, 'dist/app.js'));
const head = Buffer.from(`giptv-tizen:${build}:${version}\n`);
const sig = sign(null, Buffer.concat([head, code]), key).toString('base64');
const file = `app-${build}.js`;

mkdirSync(out, { recursive: true });
writeFileSync(join(out, file), code);
// shell = SHELL_VERSION de src/updater/shared.ts (mudar os dois juntos).
// Novidades desta versão (CHANGELOG.md), para a janela "Nova versão" da app.
// Fora da assinatura: só texto a mostrar, o código continua verificado.
const log = readFileSync(join(root, 'CHANGELOG.md'), 'utf8');
const section = log.split(/^## /m).find((s) => s.startsWith(`${version}\n`) || s.startsWith(`${version}\r\n`)) ?? '';
const notes = section.split(/\r?\n/).filter((l) => /^\s*-\s+/.test(l)).map((l) => l.replace(/^\s*-\s+/, '').trim()).slice(0, 12);
const manifest = { build, version, commit, file, size: code.length, sig, shell: 1, notes };
writeFileSync(join(out, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
console.log(`Publicar ${version} n.º ${build} (${commit}): ${file}, ${code.length} bytes`);
