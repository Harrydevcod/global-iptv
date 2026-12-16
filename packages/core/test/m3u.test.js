import { test } from 'node:test';
import { deepStrictEqual, throws } from 'node:assert';
import { parseM3u } from '../src/m3u.js';

test('extrai entradas e preserva vírgulas no título', () => {
  deepStrictEqual(parseM3u('\uFEFF#EXTM3U\r\n#EXTINF:-1 tvg-id="1",Canal, HD\r\nhttps://example.invalid/live\r\n'), [
    { title: 'Canal, HD', url: 'https://example.invalid/live' },
  ]);
});

test('ignora linhas isoladas e entradas incompletas', () => {
  deepStrictEqual(parseM3u('https://example.invalid/orphan\n#EXTINF:-1,Sem endereço'), []);
});

test('não confunde vírgula num atributo com o início do título', () => {
  deepStrictEqual(parseM3u('#EXTINF:-1 group-title="Filmes, séries",Canal\nstream'), [
    { title: 'Canal', url: 'stream' },
  ]);
});

test('rejeita valores que não são texto', () => {
  throws(() => parseM3u(null), TypeError);
});
