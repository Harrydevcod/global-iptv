// Listas M3U (#EXTM3U / #EXTINF), para quem não tem conta Xtream.
// Cada entrada vira canal, filme ou episódio de série conforme o endereço
// (/movie/, /series/) ou o nome (S01E02). Os ids são números da própria lista.
import type { Category, Channel, VodItem } from './xtream';

export interface M3uPlaylist {
  liveCats: Category[];
  live: Channel[];
  movieCats: Category[];
  movies: VodItem[];
  seriesCats: Category[];
  series: VodItem[];
  /** Episódios de cada série (id da série → temporada → episódios). */
  episodes: Map<string, Map<string, VodItem[]>>;
  /** Guia indicado no cabeçalho (#EXTM3U url-tvg="…"). */
  tvgUrl?: string;
}

function attr(line: string, name: string): string {
  const m = new RegExp(`${name}="([^"]*)"`, 'i').exec(line);
  return m ? m[1].trim() : '';
}

const EP = /^(.*?)[\s._-]*S(\d{1,2})[\s._-]*E(\d{1,3})\b/i;
const VIDEO_EXT = /\.(mp4|mkv|avi|mov|m4v|wmv|flv|webm)(\?|$)/i;

/** Ano entre parênteses no nome ("Filme (2019)"). */
const yearOf = (name: string) => Number(/\((19|20)\d{2}\)/.exec(name)?.[0].slice(1, 5)) || 0;

export function parseM3u(text: string): M3uPlaylist {
  const out: M3uPlaylist = { liveCats: [], live: [], movieCats: [], movies: [], seriesCats: [], series: [], episodes: new Map() };
  const cats = { live: new Map<string, string>(), movie: new Map<string, string>(), series: new Map<string, string>() };
  const catId = (kind: 'live' | 'movie' | 'series', name: string) => {
    const m = cats[kind];
    const key = name || 'Sem grupo';
    let id = m.get(key);
    if (!id) {
      id = String(m.size + 1);
      m.set(key, id);
    }
    return id;
  };
  const seriesByName = new Map<string, VodItem>();
  let n = 0;
  let info = '';
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    if (!line) continue;
    if (/^#EXTM3U/i.test(line)) {
      const g = attr(line, 'url-tvg') || attr(line, 'x-tvg-url');
      if (g) out.tvgUrl = g.split(',')[0].trim();
      continue;
    }
    if (line.startsWith('#EXTINF')) {
      info = line;
      continue;
    }
    if (line.startsWith('#')) continue;
    if (!/^https?:\/\//i.test(line) || !info) {
      info = '';
      continue;
    }
    const comma = info.lastIndexOf(',');
    const name = (comma >= 0 ? info.slice(comma + 1) : '').trim() || attr(info, 'tvg-name');
    const group = attr(info, 'group-title');
    const logo = attr(info, 'tvg-logo');
    const tvgId = attr(info, 'tvg-id');
    const id = String(++n);
    const url = line;
    info = '';
    if (!name) continue;
    const ep = EP.exec(name);
    const isSeries = /\/series\//i.test(url) || (!!ep && VIDEO_EXT.test(url));
    const isMovie = !isSeries && (/\/movie\//i.test(url) || VIDEO_EXT.test(url));
    if (isSeries) {
      const showName = (ep?.[1] || name).replace(/[\s._-]+$/, '').trim() || name;
      let show = seriesByName.get(showName);
      if (!show) {
        show = { id: String(++n), name: showName, kind: 'series', ext: '', categoryId: catId('series', group), cover: logo, rating: '', added: 0, year: yearOf(showName) };
        seriesByName.set(showName, show);
        out.series.push(show);
        out.episodes.set(show.id, new Map());
      }
      const season = String(Number(ep?.[2] ?? 1));
      const seasons = out.episodes.get(show.id)!;
      const list = seasons.get(season) ?? [];
      list.push({ id, name, kind: 'series', ext: 'ts', categoryId: show.categoryId, cover: logo || show.cover, rating: '', added: 0, year: 0, url, episode: Number(ep?.[3] ?? list.length + 1) });
      seasons.set(season, list);
    } else if (isMovie) {
      out.movies.push({ id, name, kind: 'movie', ext: 'mp4', categoryId: catId('movie', group), cover: logo, rating: '', added: 0, year: yearOf(name), url });
    } else {
      out.live.push({ id, num: out.live.length + 1, name, logo: /^https?:\/\//.test(logo) ? logo : '', categoryId: catId('live', group), epgId: tvgId, catchup: false, archiveDays: 0, url });
    }
  }
  for (const s of out.episodes.values()) for (const l of s.values()) l.sort((a, b) => (a.episode ?? 0) - (b.episode ?? 0));
  const toCats = (m: Map<string, string>): Category[] => [...m.entries()].map(([name, id]) => ({ id, name }));
  out.liveCats = toCats(cats.live);
  out.movieCats = toCats(cats.movie);
  out.seriesCats = toCats(cats.series);
  return out;
}
