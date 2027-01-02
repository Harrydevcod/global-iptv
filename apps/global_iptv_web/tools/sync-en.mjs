// Copia as traduções inglesas da app Flutter (lib/l10n/en.dart) para a app
// web, para as duas usarem as mesmas frases. Correr depois de mudar en.dart:
//   node tools/sync-en.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const src = resolve(here, '../../global_iptv/lib/l10n/en.dart');
const out = resolve(here, '../src/i18n/en.flutter.json');
const dart = readFileSync(src, 'utf8');
const body = dart.slice(dart.indexOf('{') + 1, dart.lastIndexOf('}'));

// Tokens: literais '...' ou "..." (com escapes), ':' e ','.
const tokens = [];
let i = 0;
while (i < body.length) {
  const c = body[i];
  if (c === '/' && body[i + 1] === '/') {
    i = body.indexOf('\n', i);
    if (i < 0) break;
    continue;
  }
  if (c === "'" || c === '"') {
    let s = '';
    i++;
    while (body[i] !== c) {
      if (body[i] === '\\') {
        const n = body[i + 1];
        s += n === 'n' ? '\n' : n === 't' ? '\t' : n;
        i += 2;
      } else s += body[i++];
    }
    i++;
    const last = tokens[tokens.length - 1];
    if (last && last.t === 's') last.v += s; // 'a' 'b' juntos
    else tokens.push({ t: 's', v: s });
    continue;
  }
  if (c === ':' || c === ',') tokens.push({ t: c });
  i++;
}
const map = {};
for (let k = 0; k + 2 < tokens.length; k++) {
  if (tokens[k].t === 's' && tokens[k + 1].t === ':' && tokens[k + 2].t === 's') {
    map[tokens[k].v] = tokens[k + 2].v;
    k += 2;
  }
}
writeFileSync(out, JSON.stringify(map, null, 1) + '\n');
console.log(`${Object.keys(map).length} frases → ${out}`);
