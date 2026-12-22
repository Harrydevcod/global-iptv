import { describe, expect, it } from 'vitest';
import { ChannelLibrary } from './library';
import { nowAndNext, parseShortEpg } from './epg';
import { tierOf } from './quality';

function memory() {
  const m = new Map<string, string>();
  return { getItem: (k: string) => m.get(k) ?? null, setItem: (k: string, v: string) => void m.set(k, v) };
}
const ch = (id: string) => ({ id, name: `Canal ${id}`, logo: '', num: 0, categoryId: '1', epgId: '' });

describe('biblioteca', () => {
  it('favoritos e recentes por conta, guardados', () => {
    const s = memory();
    const lib = new ChannelLibrary('a', s);
    lib.toggleFavorite(ch('1'));
    lib.watched(ch('2'));
    lib.watched(ch('3'));
    lib.watched(ch('2'));
    const again = new ChannelLibrary('a', s);
    expect(again.isFavorite('1')).toBe(true);
    expect(again.recents.map((r) => r.id)).toEqual(['2', '3']);
    expect(new ChannelLibrary('b', s).favorites).toEqual([]);
  });
  it('modo anónimo não guarda recentes', () => {
    const lib = new ChannelLibrary('a', memory());
    lib.watched(ch('1'), true);
    expect(lib.recents).toEqual([]);
  });
});

describe('guia', () => {
  it('lê o guia curto em base64 e diz agora / a seguir', () => {
    const b64 = (t: string) => Buffer.from(t, 'utf8').toString('base64');
    const progs = parseShortEpg({
      epg_listings: [
        { title: b64('Jornal'), start_timestamp: '1000', stop_timestamp: '2000' },
        { title: b64('Notícias'), start_timestamp: '2000', stop_timestamp: '3000' },
        { title: b64('Mau'), start_timestamp: '3000', stop_timestamp: '2500' },
      ],
    });
    expect(progs.map((p) => p.title)).toEqual(['Jornal', 'Notícias']);
    const [now, next] = nowAndNext(progs, new Date(1500 * 1000));
    expect(now?.title).toBe('Jornal');
    expect(next?.title).toBe('Notícias');
  });
  it('selo de qualidade pelo nome', () => {
    expect(tierOf('Sport TV 1 HD')).toBe('HD');
    expect(tierOf('PT| SIC FHD')).toBe('FHD');
    expect(tierOf('RTP 4K')).toBe('4K');
    expect(tierOf('RTC')).toBe(null);
  });
  it('A minha lista: junta, tira e guarda por conta', () => {
    const s = memory();
    const lib = new ChannelLibrary('a', s);
    const film = { id: '7', name: 'Filme', kind: 'movie' as const, ext: 'mp4', categoryId: '1', cover: '', rating: '', added: 0, year: 2020, plot: 'longo' };
    expect(lib.toggleMyList(film)).toBe(true);
    expect(lib.inMyList({ id: '7', kind: 'series' })).toBe(false);
    const again = new ChannelLibrary('a', s);
    expect(again.inMyList(film)).toBe(true);
    expect(again.myList[0].plot).toBeUndefined();
    expect(again.toggleMyList(film)).toBe(false);
    expect(again.myList).toHaveLength(0);
  });
  it('grupos: esconder, fixar e ordenar', () => {
    const s = memory();
    const lib = new ChannelLibrary('a', s);
    lib.togglePinnedGroup('1');
    lib.togglePinnedGroup('2');
    lib.movePinnedGroup('2', -1);
    expect(lib.pinnedGroups).toEqual(['2', '1']);
    expect(lib.toggleHiddenGroup('1')).toBe(true);
    expect(lib.pinnedGroups).toEqual(['2']);
    const again = new ChannelLibrary('a', s);
    expect(again.hiddenGroups).toEqual(['1']);
    again.showAllGroups();
    expect(again.hiddenGroups).toEqual([]);
  });
});
