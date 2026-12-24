import { describe, expect, it } from 'vitest';
import { zipSync } from 'fflate';
import { OpenSubtitles, SubDl, queryFromTitle, searchAll, subtitleFromArchive, type Fetcher } from './online';

const srt = '1\n00:00:01,000 --> 00:00:02,000\nOlá\n';
const reply = (status: number, body: unknown) => ({ status, bytes: async () => (body instanceof Uint8Array ? body : new TextEncoder().encode(JSON.stringify(body))) });

describe('legendas online', () => {
  it('limpa o título como a app Android', () => {
    expect(queryFromTitle('PT - Casa de Papel S02E05 (2017) [PT] 1080p')).toMatchObject({ title: 'Casa de Papel', season: 2, episode: 5 });
    expect(queryFromTitle('Fogo Lento (2010)')).toMatchObject({ title: 'Fogo Lento', year: 2010 });
    // Siglas de língua/país do fornecedor saem do título.
    for (const [raw, title] of [
      ['EN - The Matrix (1999)', 'The Matrix'],
      ['EN| The Matrix', 'The Matrix'],
      ['|PT| Os Maias', 'Os Maias'],
      ['[PT-BR] Cidade de Deus', 'Cidade de Deus'],
      ['4K-FR Amélie', 'Amélie'],
      ['EN Breaking Bad S01E02', 'Breaking Bad'],
      ['The Matrix EN', 'The Matrix'],
      ['The Matrix - PT', 'The Matrix'],
      ['Matrix (EN)', 'Matrix'],
      ['It Follows', 'It Follows'],
      ['IT - La grande bellezza', 'La grande bellezza'],
      ['|IT| Gomorra S01E01', 'Gomorra'],
      ['[IT] Suburra', 'Suburra'],
      ['IT: Il Divo', 'IT Il Divo'],
      ['ITA - Perfetti sconosciuti', 'Perfetti sconosciuti'],
      ['IT (2017)', 'IT'],
      ['IT Chapter Two', 'Chapter Two'],
      ['IT Capítulo Dois - PT', 'Capítulo Dois'],
      ['Gomorra IT', 'Gomorra'],
      // Os mesmos casos da app PC/Android (subtitle_providers_test.dart).
      ['EN - Gladiator (2000)', 'Gladiator'],
      ['PT-BR | O Gladiador', 'O Gladiador'],
      ['|EN| Gladiator', 'Gladiator'],
      ['EN: Gladiator', 'Gladiator'],
      ['4K-EN - Dune', 'Dune'],
      ['Gladiator - VOSTFR', 'Gladiator'],
      ['Gladiator EN 1080p', 'Gladiator'],
      ['FR | MULTI - Amélie', 'Amélie'],
      ['IT - Gomorra (2008)', 'Gomorra'],
      ['La vita è bella IT', 'La vita è bella'],
      ['Up: Altamente', 'Up Altamente'],
      ['La.Casa.de.Papel.S02E05.720p', 'La Casa de Papel'],
      // Sigla que é palavra, seguida de ":" no início: faz parte do título.
      ['IT: Capítulo Dois', 'IT Capítulo Dois'],
      ['TV: O Filme', 'TV O Filme'],
      ['EN: Gladiator (2000)', 'Gladiator'],
      ['PT', 'PT'],
    ]) expect(queryFromTitle(raw).title).toBe(title);
    // 2.ª tentativa (sem resultados): mantém as siglas.
    expect(queryFromTitle('IT Gomorra', undefined, true).title).toBe('IT Gomorra');
  });

  it('OpenSubtitles: procura, descarrega e manda a chave só no cabeçalho', async () => {
    const calls: { url: string; headers?: Record<string, string>; method?: string }[] = [];
    const http: Fetcher = async (url, init) => {
      calls.push({ url, headers: init?.headers, method: init?.method });
      if (url.includes('/subtitles?')) return reply(200, { data: [{ attributes: { release: 'Fogo.Lento.2010', language: 'pt-PT', download_count: 9, files: [{ file_id: 42 }] } }] });
      if (url.endsWith('/download')) return reply(200, { link: 'https://dl.opensubtitles.com/x.srt' });
      return reply(200, new TextEncoder().encode(srt));
    };
    const os = new OpenSubtitles('CHAVE', http);
    const [r] = await os.search(queryFromTitle('Fogo Lento (2010)'));
    expect(r).toMatchObject({ name: 'Fogo.Lento.2010', language: 'pt-PT', handle: '42' });
    expect(calls[0].url).toContain('query=fogo%20lento');
    expect(calls[0].url).toContain('year=2010');
    expect(calls[0].url).not.toContain('CHAVE');
    expect(calls[0].headers?.['Api-Key']).toBe('CHAVE');
    const doc = await os.download(r);
    expect(doc.cues[0].text).toBe('Olá');
    expect(calls[1].method).toBe('POST');
  });

  it('SubDL: zip com várias legendas escolhe a maior', async () => {
    const zip = zipSync({ 'a/pequena.srt': new TextEncoder().encode(srt), 'grande.srt': new TextEncoder().encode(srt + '\n2\n00:00:03,000 --> 00:00:04,000\nMais\n'), 'leia.txt': new Uint8Array([1]) });
    const http: Fetcher = async (url) =>
      url.includes('api.subdl.com') ? reply(200, { status: true, subtitles: [{ url: '/subtitle/1.zip', release_name: 'Fogo', lang: 'BR_PT' }] }) : reply(200, zip);
    const s = new SubDl('k', http);
    const [r] = await s.search(queryFromTitle('Fogo Lento'));
    const doc = await s.download(r);
    expect(doc.cues).toHaveLength(2);
    expect(subtitleFromArchive(new TextEncoder().encode(srt), 'x').cues).toHaveLength(1);
  });

  it('um fornecedor com erro não apaga o outro; PT primeiro', async () => {
    const bad: Fetcher = async () => reply(401, {});
    const good: Fetcher = async () => reply(200, { status: true, subtitles: [{ url: '/1.zip', release_name: 'EN', lang: 'EN' }, { url: '/2.zip', release_name: 'PT', lang: 'PT' }] });
    const { results, errors } = await searchAll(queryFromTitle('X'), [new OpenSubtitles('k', bad), new SubDl('k', good)]);
    expect(results.map((r) => r.name)).toEqual(['PT', 'EN']);
    expect(errors[0]).toContain('recusou a chave');
  });
});

describe('SubDL: descarga', () => {
  it('aceita endereço completo, tenta de novo com a chave e explica o bloqueio', async () => {
    const reply = (status: number, body: Uint8Array | string = '') => ({ status, bytes: async () => (typeof body === 'string' ? new TextEncoder().encode(body) : body) });
    expect(SubDl.downloadUrl('/subtitle/1.zip')).toBe('https://dl.subdl.com/subtitle/1.zip');
    expect(SubDl.downloadUrl('https://dl.subdl.com/subtitle/2.zip')).toBe('https://dl.subdl.com/subtitle/2.zip');
    expect(SubDl.downloadUrl('https://mal.exemplo/x.zip')).toBeNull();
    const seen: string[] = [];
    const s = new SubDl('chave', async (url) => {
      seen.push(url);
      return reply(403, '<html>cloudflare cf-ray</html>');
    });
    await expect(s.download({ provider: s, name: 'x', language: 'PT', handle: '/subtitle/3.zip', downloads: 0 })).rejects.toThrow(/bloqueou/);
    expect(seen).toEqual(['https://dl.subdl.com/subtitle/3.zip', 'https://dl.subdl.com/subtitle/3.zip?api_key=chave']);
  });
});
