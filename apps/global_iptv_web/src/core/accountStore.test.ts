import { describe, expect, it } from 'vitest';
import { accountSecrets, mapUrls, redact, restore, storeId } from './accountStore';

describe('accountStore', () => {
  it('nome opaco e estável, sem servidor nem utilizador', () => {
    const k = 'http://srv.exemplo:8080|joaosilva';
    expect(storeId(k)).toBe(storeId(k));
    expect(storeId(k)).not.toContain('joao');
    expect(storeId(k)).not.toBe(storeId(k + 'x'));
  });

  it('tira as credenciais da lista M3U dos endereços e repõe-nas iguais', () => {
    const sec = accountSecrets({ server: 'http://h:80/get.php?username=joao%40cv&password=p%26ss123&type=m3u_plus', username: '', password: '', m3u: true });
    expect(sec).toEqual(expect.arrayContaining(['joao@cv', 'p&ss123']));
    const urls = ['http://h:80/joao@cv/p&ss123/1.ts', 'http://h:80/live/joao%40cv/p%26ss123/2.m3u8', 'http://outro/3.ts'];
    const hidden = urls.map((u) => redact(u, sec));
    for (const h of hidden) expect(h).not.toMatch(/joao|p&ss|p%26ss/);
    expect(hidden.map((h) => restore(h, sec))).toEqual(urls);
  });

  it('contas Xtream: utilizador e palavra-passe', () => {
    const sec = accountSecrets({ server: 'http://h', username: 'ana', password: 'xpto99' });
    const list = mapUrls([{ url: 'http://h/movie/ana/xpto99/5.mp4' }, { id: 1 } as { url?: string }], (u) => redact(u, sec));
    expect(list[0].url).not.toMatch(/ana|xpto/);
    expect(restore(list[0].url!, sec)).toBe('http://h/movie/ana/xpto99/5.mp4');
  });
});
