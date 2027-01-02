#!/usr/bin/env node
// Recetor do "Enviar registo para o PC" da app da TV. Só para testes na rede
// de casa: grava cada lote em tv-log.ndjson e, com Ctrl+C (ou GET /resumo),
// mostra mediana/máximo por tecla, bloqueios, erros e memória.
// Uso: node tools/log-receiver.mjs [porta=9100] [ficheiro=tv-log.ndjson]
import { appendFileSync, readFileSync, existsSync } from 'node:fs';
import { createServer } from 'node:http';

const port = Number(process.argv[2] ?? 9100);
const file = process.argv[3] ?? 'tv-log.ndjson';
const names = { 13: 'OK', 37: 'esquerda', 38: 'cima', 39: 'direita', 40: 'baixo', 10009: 'Return', 10252: 'play/pausa', 427: 'canal+', 428: 'canal-', 10135: 'Tools' };

function summary() {
  if (!existsSync(file)) return 'Sem dados.';
  const rows = readFileSync(file, 'utf8').trim().split('\n').filter(Boolean).map((l) => JSON.parse(l));
  const keys = {};
  const blocks = [];
  const steps = {};
  const errs = [];
  const mem = [];
  let version = '';
  for (const r of rows) {
    version = r.v || version;
    if (r.k === 'key') (keys[names[r.code] ?? r.code] ??= []).push(r.ms);
    else if (r.k === 'block') blocks.push(r.ms);
    else if (r.k === 'step') (steps[r.step] ??= []).push(r.ms);
    else if (['error', 'rejection', 'warn'].includes(r.k)) errs.push(`${new Date(r.t).toLocaleTimeString()} ${r.k}: ${r.msg}${r.stack ? `\n    ${r.stack.split('\n').slice(0, 4).join('\n    ')}` : ''}`);
    else if (r.k === 'mem' || r.k === 'start') mem.push(r);
  }
  const med = (a) => [...a].sort((x, y) => x - y)[Math.floor(a.length / 2)];
  const out = [`Versão: ${version}  Registos: ${rows.length}`, '', 'Teclas (ms até o ecrã reagir):'];
  for (const [k, a] of Object.entries(keys)) out.push(`  ${k.padEnd(11)} n=${String(a.length).padEnd(4)} mediana=${med(a)}  máx=${Math.max(...a)}`);
  out.push('', `Bloqueios >150 ms: ${blocks.length}${blocks.length ? `  (máx ${Math.max(...blocks)} ms, mediana ${med(blocks)} ms)` : ''}`);
  if (Object.keys(steps).length) {
    out.push('', 'Passos do leitor (ms):');
    for (const [k, a] of Object.entries(steps)) out.push(`  ${k.padEnd(18)} n=${String(a.length).padEnd(4)} mediana=${med(a)}  máx=${Math.max(...a)}`);
  }
  const h = mem.map((m) => m.heapMB).filter((x) => x != null);
  const f = mem.map((m) => m.freeMB).filter((x) => x != null);
  if (h.length) out.push(`Memória JS: ${h[0]} → ${h[h.length - 1]} MB (máx ${Math.max(...h)} MB)`);
  if (f.length) out.push(`Memória livre da TV: ${f[0]} → ${f[f.length - 1]} MB (mín ${Math.min(...f)} MB de ${mem[mem.length - 1].deviceMB} MB)`);
  const nd = mem.map((m) => m.nodes).filter((x) => x != null);
  if (nd.length) out.push(`Elementos na página: ${nd[0]} → ${nd[nd.length - 1]} (máx ${Math.max(...nd)})`);
  out.push(`Motor: ${[...new Set(mem.map((m) => m.engine))].join(', ')}`);
  out.push('', `Erros/avisos (${errs.length}):`, ...errs.slice(-40));
  return out.join('\n');
}

createServer((req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
  if (req.method === 'OPTIONS') return res.end();
  if (req.method === 'GET') {
    res.setHeader('Content-Type', 'text/plain; charset=utf-8');
    return res.end(summary());
  }
  let body = '';
  req.on('data', (c) => (body += c));
  req.on('end', () => {
    try {
      const b = JSON.parse(body);
      const lines = b.entries.map((e) => JSON.stringify({ v: b.v, ...e })).join('\n');
      appendFileSync(file, lines + '\n');
      const keys = b.entries.filter((e) => e.k === 'key').map((e) => `${names[e.code] ?? e.code}:${e.ms}`);
      const st = b.entries.filter((e) => e.k === 'step' && e.ms >= 100).map((e) => `${e.step}:${e.ms}`);
      if (st.length) console.log(`   passos lentos: ${st.join(' ')}`);
      const bad = b.entries.filter((e) => ['error', 'rejection'].includes(e.k)).length;
      console.log(`${new Date().toLocaleTimeString()} ${b.entries.length} registos${keys.length ? ` | teclas ${keys.join(' ')}` : ''}${bad ? ` | ${bad} ERROS` : ''}`);
    } catch (e) {
      console.log('lote inválido', e.message);
    }
    res.end('ok');
  });
}).listen(port, '0.0.0.0', () => console.log(`A receber na porta ${port} (ficheiro ${file}). Resumo: http://localhost:${port}/ ou Ctrl+C.`));

process.on('SIGINT', () => {
  console.log('\n' + summary());
  process.exit(0);
});
