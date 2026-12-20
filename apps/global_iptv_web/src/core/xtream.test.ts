import { describe, expect, it } from 'vitest';
import { XtreamClient, XtreamError, cleanServerInput, parseServer } from './xtream';

const account = { server: 'http://tv.exemplo:8080/', username: 'ana', password: 'p@ss' };

function fakeFetch(routes: Record<string, unknown>) {
  const calls: string[] = [];
  const fetcher = async (url: string) => {
    calls.push(url);
    const action = new URL(url).searchParams.get('action') ?? '';
    if (!(action in routes)) return new Response('nope', { status: 404 });
    return new Response(JSON.stringify(routes[action]));
  };
  return { fetcher, calls };
}

describe('parseServer', () => {
  it('tira a barra final', () => {
    expect(parseServer(' http://tv.exemplo:8080/ ')).toBe('http://tv.exemplo:8080');
  });
  it('recusa endereços inválidos', () => {
    for (const v of ['', 'ftp://x', 'http://u:p@x', 'http://x/?a=1', 'tv.exemplo']) {
      expect(() => parseServer(v)).toThrow(XtreamError);
    }
  });
});

describe('cleanServerInput', () => {
  it('acrescenta http:// e tira caminhos da API', () => {
    expect(cleanServerInput(' tv.exemplo:8080/ ').server).toBe('http://tv.exemplo:8080');
    expect(cleanServerInput('https://tv.exemplo/player_api.php').server).toBe('https://tv.exemplo');
  });
  it('tira utilizador e palavra-passe de uma ligação M3U colada', () => {
    expect(cleanServerInput('http://tv.exemplo:80/get.php?username=ana&password=s3gr3do&type=m3u_plus')).toEqual({
      server: 'http://tv.exemplo',
      username: 'ana',
      password: 's3gr3do',
    });
  });
});

describe('XtreamClient', () => {
  it('entra na conta e lê o estado', async () => {
    const { fetcher, calls } = fakeFetch({ '': { user_info: { auth: 1, status: 'Active', exp_date: '1800000000', max_connections: '2' } } });
    const info = await new XtreamClient(account, fetcher).login();
    expect(info.status).toBe('Active');
    expect(info.maxConnections).toBe(2);
    expect(info.expiresAt?.getTime()).toBe(1800000000 * 1000);
    expect(calls[0]).toBe('http://tv.exemplo:8080/player_api.php?username=ana&password=p%40ss');
  });

  it('recusa credenciais erradas', async () => {
    const { fetcher } = fakeFetch({ '': { user_info: { auth: 0 } } });
    await expect(new XtreamClient(account, fetcher).login()).rejects.toThrow('incorretos');
  });

  it('lê categorias e canais, ignorando linhas estragadas', async () => {
    const { fetcher, calls } = fakeFetch({
      get_live_categories: [{ category_id: '1', category_name: ' Notícias ' }, { category_id: '', category_name: 'x' }, null],
      get_live_streams: [
        { stream_id: 10, num: 1, name: 'RTC', stream_icon: 'http://img/rtc.png', category_id: '1', tv_archive: 1 },
        { stream_id: 'abc', name: 'Mau' },
        { stream_id: 11, name: '', category_id: '1' },
        { stream_id: 12, name: 'TCV', stream_icon: 'lixo', category_id: '1' },
      ],
    });
    const client = new XtreamClient(account, fetcher);
    expect(await client.liveCategories()).toEqual([{ id: '1', name: 'Notícias' }]);
    const channels = await client.liveStreams('1');
    expect(channels.map((c) => c.name)).toEqual(['RTC', 'TCV']);
    expect(channels[0].catchup).toBe(true);
    expect(channels[1].logo).toBe('');
    expect(calls[1]).toContain('category_id=1');
  });

  it('monta o endereço do canal em TS ou HLS', () => {
    const client = new XtreamClient(account);
    expect(client.liveUrl({ id: '10' }, 'ts')).toBe('http://tv.exemplo:8080/live/ana/p%40ss/10.ts');
    expect(client.liveUrl({ id: '10' }, 'm3u8')).toBe('http://tv.exemplo:8080/live/ana/p%40ss/10.m3u8');
    expect(() => client.liveUrl({ id: '../x' }, 'ts')).toThrow(XtreamError);
  });

  it('dá erro claro quando o servidor não é Xtream', async () => {
    const fetcher = async () => new Response('<html>');
    await expect(new XtreamClient(account, fetcher).login()).rejects.toThrow('servidor Xtream');
  });
});
