import { SkeletonPosters } from '../ui/Skeleton';
import { sizedImage } from '../core/imageSize';
import { becauseYouWatched, categoryAffinity, pickedForYou, sortByAffinity } from '../core/recommend';
import { useEffect, useMemo, useRef, useState } from 'react';
import { applyVodCountries, loadVodCountries } from '../core/vodCountries';
import { useAllowed, useApp, useLibraryVersion, useProgressVersion } from '../app/state';
import { useBack } from '../app/back';
import { cleanCategoryName } from '../core/categories';
import { formatTime } from '../core/epg';
import { pickFeatured } from '../core/featured';
import { searchByName } from '../core/search';
import { loadInfo, loadVod, peekVod, type VodData } from '../core/vodCache';
import { ratingOf, XtreamError, type VodInfo, type VodItem, type VodKind } from '../core/xtream';
import { Button, IconButton, Segmented } from '../ui/Button';
import { CatalogTopBar, ErrorCard } from '../ui/CatalogParts';
import { buildGroups, CategorySidebar, countBy, SideNavItem, type GroupMode } from '../ui/CategorySidebar';
import { FocusContext, setFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import { focusFrame, PosterArt, PosterCard, PosterRow, POSTER_H, POSTER_W } from '../ui/Poster';
import { Meta } from '../ui/Meta';
import { PinDialog } from '../ui/PinDialog';
import { VirtualGrid } from '../ui/VirtualGrid';
import { LazyRow } from '../ui/LazyRow';
import { tr } from '../i18n';
import { video } from '../player';
import { wrapUrl } from '../platform/platform';
import { designRect } from '../ui/scale';

// Filmes e Séries ao estilo das plataformas de streaming (lib/tv/movie_browse.dart):
// destaque grande que roda, filas (Continuar a ver, Novidades, Mais bem
// avaliados, uma por categoria); com categoria, pesquisa ou ano: mosaico ou lista.

type Layout = 'grid' | 'list';
interface Memory {
  sel: string;
  mode: GroupMode;
  open: string[];
  layout: Layout;
  year: number | null;
  cursor: number;
  focus: string | null;
}
const memory = new Map<string, Memory>();

const words = {
  movie: { search: 'Pesquisar filmes', all: 'Todos os filmes', play: 'Ver', loading: 'A carregar filmes…', error: 'Não foi possível carregar os filmes.', empty: 'Sem filmes.' },
  series: { search: 'Pesquisar séries', all: 'Todas as séries', play: 'Episódios', loading: 'A carregar séries…', error: 'Não foi possível carregar as séries.', empty: 'Sem séries.' },
};

/** Abrir um título: filmes vão aos detalhes; séries também (com "Episódios"). */
export function useOpenItem() {
  const app = useApp();
  return (item: VodItem) => app.push({ name: 'details', item });
}

/** "Ver": filme no leitor (retoma onde ficou); série vai aos episódios. */
export function usePlayItem() {
  const app = useApp();
  return (item: VodItem) => {
    if (item.kind === 'series') return app.push({ name: 'episodes', series: item });
    app.push({ name: 'vod', queue: [item], index: 0 });
  };
}

/* ---------- destaque ---------- */

/**
 * Filme a passar sem som num retângulo (art) depois de `delay` ms parado no
 * mesmo título; 30 s no máximo e volta à imagem. Desligável em Definições.
 */
function useMutedPreview(it: VodItem | undefined, active: boolean, art: React.RefObject<HTMLDivElement>, delay: number) {
  const app = useApp();
  const [live, setLive] = useState(false);
  const previewing = useRef(false);
  useEffect(() => {
    setLive(false);
    if (!it || !active || !app.settings.heroPreview || !app.client || video.state.active) return;
    let url: string;
    try {
      url = wrapUrl(it.url ?? app.client.vodUrl(it));
    } catch {
      return;
    }
    let started = false;
    const begin = setTimeout(() => {
      if (!art.current || video.state.active) return;
      const r = designRect(art.current);
      if (r.w < 50 || r.y > 700 || r.y + r.h < 0) return;
      started = true;
      previewing.current = true;
      video.play(url, r, {
        onFirstFrame: () => {
          if (!video.setMuted(true)) return stopPreview();
          // Salta a abertura: ~20% do filme (máx. 8 min), como uma montra.
          const d = video.time().duration;
          if (d > 180000) video.seek(Math.min(8 * 60000, d * 0.2));
          setLive(true);
        },
        onBuffering: () => undefined,
        onError: () => stopPreview(),
        onEnded: () => stopPreview(),
      });
      video.setMuted(true);
    }, delay);
    const end = setTimeout(() => stopPreview(), delay + 30000);
    function stopPreview() {
      clearTimeout(end);
      setLive(false);
      if (previewing.current) {
        previewing.current = false;
        // Só pára o que é nosso (ao carregar em Ver, o filme já está noutro ecrã).
        if (video.state.url === url) video.stop();
      }
    }
    return () => {
      clearTimeout(begin);
      clearTimeout(end);
      if (started) stopPreview();
    };
  }, [it?.id, active, app.settings.heroPreview]);
  return { live, previewing };
}

/**
 * Painel fixo por cima das filas (como a Netflix na TV): mostra o título em
 * foco; depois de uns segundos parado, o filme passa sem som à direita.
 */
function Spotlight({ item, kind }: { item: VodItem; kind: VodKind }) {
  const app = useApp();
  const [info, setInfo] = useState<{ id: string; info: VodInfo } | null>(null);
  const art = useRef<HTMLDivElement>(null);
  const { live } = useMutedPreview(item, kind === 'movie', art, 2500);
  useEffect(() => {
    let alive = true;
    const client = app.client;
    if (!client) return;
    loadInfo(client, item)
      .then((i) => alive && setInfo({ id: item.id, info: i }))
      .catch(() => undefined);
    return () => {
      alive = false;
    };
  }, [item.id]);
  const i = info?.id === item.id ? info.info : undefined;
  const wide = i?.backdrop || '';
  const metaParts = [i?.year || (item.year ? String(item.year) : ''), i?.duration ?? '', i?.genre ?? ''];
  return (
    <div className="relative mt-4 h-[214px] flex-none rounded-[18px] overflow-hidden" style={{ background: live ? 'transparent' : 'var(--c-bg-deep)', border: '1px solid var(--c-white-06)' }}>
      {/* Com o filme a passar, só a parte do texto tem fundo (o vídeo está por baixo da página). */}
      {live && <div className="absolute left-0 top-0 h-full bg-[var(--c-bg-deep)]" style={{ right: 380 }} />}
      <div ref={art} className="absolute right-0 top-0 h-full" style={{ width: 380, background: live ? 'transparent' : undefined }}>
        {!live &&
          (wide ? (
            <img key={wide} src={sizedImage(wide, 780)} alt="" className="w-full h-full" style={{ objectFit: 'cover', objectPosition: 'top center' }} />
          ) : (
            <div className="absolute top-[14px]" style={{ right: 28 }}>
              <PosterArt bare item={{ name: i?.title || item.name, cover: i?.poster || item.cover, rating: '' }} width={124} height={186} />
            </div>
          ))}
      </div>
      {!live && wide && <div className="absolute top-0 h-full" style={{ right: 0, width: 380, background: 'linear-gradient(90deg, var(--c-bg-deep) 0%, var(--c-bg-deep-00) 45%)' }} />}
      <div className="absolute left-0 top-0 h-full flex flex-col justify-center" style={{ right: 400, padding: '0 28px' }}>
        <div className="text-[28px] font-extrabold leading-[1.1] tracking-[-0.3px]" style={{ display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>
          {i?.title || item.name}
        </div>
        <Meta className="mt-2 text-[14px] text-[var(--c-ink-2)]" parts={metaParts} rating={ratingOf(item)} />
        {i?.plot && (
          <div className="mt-2 text-[14px] leading-[1.4] text-[var(--c-ink-2)]" style={{ display: '-webkit-box', WebkitLineClamp: 3, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>
            {i.plot}
          </div>
        )}
      </div>
    </div>
  );
}

function Hero({ items, kind, onFocusKey }: { items: VodItem[]; kind: VodKind; onFocusKey(k: string): void }) {
  const app = useApp();
  const open = useOpenItem();
  const play = usePlayItem();
  const [index, setIndex] = useState(0);
  const [infos, setInfos] = useState<Record<string, VodInfo>>({});
  const lastKey = useRef(0);
  const { ref, focusKey, hasFocusedChild } = useTv<HTMLDivElement>({ focusKey: 'hero', trackChildren: true, saveLastFocusedChild: true, focusable: true, scroll: false });
  const item = items[index];
  const art = useRef<HTMLDivElement>(null);
  // Destaque a tocar sozinho (como a Netflix): filmes, sem som, depois de 3 s
  // parado no mesmo título; 30 s no máximo e volta à imagem.
  const { live, previewing } = useMutedPreview(items[index], hasFocusedChild && kind === 'movie', art, 3000);
  const fetchInfo = (i: number) => {
    const it = items[i % items.length];
    if (!it || infos[it.id] || !app.client) return;
    loadInfo(app.client, it)
      .then((info) => setInfos((m) => ({ ...m, [it.id]: info })))
      .catch(() => undefined);
  };

  useEffect(() => {
    fetchInfo(index);
    fetchInfo(index + 1);
  }, [index, items]);

  // Roda a cada 9 s; quem está a escolher (tecla nos últimos 20 s) não perde o título.
  useEffect(() => {
    if (items.length < 2) return;
    const onKey = () => {
      if (hasFocusedChild) lastKey.current = Date.now();
    };
    window.addEventListener('keydown', onKey);
    const t = setInterval(() => {
      if (previewing.current) return;
      if (Date.now() - lastKey.current >= 20000) setIndex((i) => (i + 1) % items.length);
    }, 9000);
    return () => {
      clearInterval(t);
      window.removeEventListener('keydown', onKey);
    };
  }, [items.length, hasFocusedChild]);

  useEffect(() => {
    if (hasFocusedChild) {
      onFocusKey('hero-play');
      try {
        ref.current?.scrollIntoView({ block: 'nearest' });
      } catch {
        // segue
      }
    }
  }, [hasFocusedChild]);

  if (!item) return null;
  const info = infos[item.id];
  // Imagem larga só quando existe; uma capa ao alto esticada fica desfocada,
  // por isso aparece inteira, à direita, como um cartaz.
  const wide = info?.backdrop || '';
  const poster = info?.poster || item.cover;
  const metaParts = [info?.year || (item.year ? String(item.year) : ''), info?.duration ?? '', info?.genre ?? ''];
  const step = (d: number) => setIndex((i) => (i + d + items.length) % items.length);
  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="relative mt-5 h-[300px] rounded-[20px] overflow-hidden flex-none" style={{ background: live ? 'transparent' : 'var(--c-bg-deep)', border: '1px solid var(--c-white-06)' }}>
        {/* Área da imagem; com o destaque a tocar fica transparente (o vídeo está por baixo). */}
        {live && <div className="absolute left-0 top-0 h-full bg-[var(--c-bg-deep)]" style={{ width: '30%' }} />}
        <div ref={art} className="absolute right-0 top-0 h-full" style={{ width: '70%' }}>
          {wide && !live && <img key={wide} src={sizedImage(wide, 1280)} alt="" className="w-full h-full" style={{ objectFit: 'cover', objectPosition: 'top center' }} />}
        </div>
        {!wide && !live && (
          <div className="absolute top-[28px]" style={{ right: 40, boxShadow: '0 18px 40px -14px var(--c-black-70)', borderRadius: 12 }}>
            <PosterArt bare item={{ name: info?.title || item.name, cover: poster, rating: '' }} width={163} height={244} />
          </div>
        )}
        <div className="absolute left-0 top-0 w-full h-full" style={{ background: 'linear-gradient(90deg, var(--c-bg-deep-95) 0%, var(--c-bg-deep-60) 45%, var(--c-bg-deep-00) 85%)' }} />
        <div className="absolute left-0 top-0 w-full h-full" style={{ background: 'linear-gradient(0deg, var(--c-bg-deep) 0%, var(--c-bg-deep-00) 50%)' }} />
        <div className="absolute left-0 bottom-0 max-w-[620px]" style={{ padding: '28px 36px 32px 36px' }}>
          <div className="text-[36px] font-extrabold leading-[1.1] tracking-[-0.5px]" style={{ display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>
            {info?.title || item.name}
          </div>
          <Meta className="mt-2 text-[14px] text-[var(--c-ink-2)]" parts={metaParts} rating={ratingOf(item)} />
          {info?.plot && (
            <div className="mt-[10px] text-[14px] leading-[1.35] text-[var(--c-ink-2)]" style={{ display: '-webkit-box', WebkitLineClamp: 3, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>
              {info.plot}
            </div>
          )}
          <div className="mt-[18px] flex items-center">
            <Button focusKey="hero-play" icon="play_arrow" label={tr(words[kind].play)} onPress={() => play(item)} />
            <div className="w-3" />
            <Button variant="outlined" icon="info" label={tr('Mais informações')} onPress={() => open(item)} />
            {items.length > 1 && (
              <>
                <div className="w-3" />
                <IconButton icon="chevron_left" title={tr('Destaque anterior')} onPress={() => step(-1)} />
                <div className="w-1" />
                <IconButton icon="chevron_right" title={tr('Destaque seguinte')} onPress={() => step(1)} />
                <div className="ml-2 text-[14px] text-muted tabular">{tr('{0} de {1}', index + 1, items.length)}</div>
              </>
            )}
          </div>
        </div>
      </div>
    </FocusContext.Provider>
  );
}

/* ---------- escolher o ano ---------- */

function YearItem({ label, selected, onPress, focusKey }: { label: string; selected: boolean; onPress(): void; focusKey?: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div ref={ref} onClick={onPress} className="flex items-center h-10 rounded-lg px-4 text-[15px]" style={{ background: focused ? 'var(--c-surface-focus)' : 'transparent', boxShadow: focused ? '0 0 0 3px var(--c-white)' : undefined }}>
      <span className="flex-1">{label}</span>
      {selected && <Icon name="check" size={20} style={{ color: 'var(--c-primary)' }} />}
    </div>
  );
}

function YearPicker({ years, value, onPick, onClose }: { years: number[]; value: number | null; onPick(y: number | null): void; onClose(): void }) {
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusKey: 'year-picker', isFocusBoundary: true, trackChildren: true, focusable: true, scroll: false });
  useEffect(() => {
    const t = setTimeout(() => setFocus(value === null ? 'year-all' : `year-${value}`), 0);
    return () => clearTimeout(t);
  }, []);
  useBack(() => {
    onClose();
    return true;
  });
  return (
    <FocusContext.Provider value={focusKey}>
      <div className="absolute left-0 top-0 w-full h-full" style={{ background: 'var(--c-black-50)', zIndex: 20 }}>
        <div ref={ref} className="absolute right-6 top-[120px] w-[260px] max-h-[540px] overflow-y-auto rounded-2xl bg-surface p-3" style={{ border: '1px solid var(--c-white-13)' }}>
          <div className="px-4 pb-2 text-[14px] font-bold text-primary">{tr('Ano de lançamento')}</div>
          <YearItem focusKey="year-all" label={tr('Todos')} selected={value === null} onPress={() => onPick(null)} />
          {years.map((y) => (
            <YearItem key={y} focusKey={`year-${y}`} label={String(y)} selected={value === y} onPress={() => onPick(y)} />
          ))}
        </div>
      </div>
    </FocusContext.Provider>
  );
}

/* ---------- separador Filmes / Séries ---------- */

export function VodTab({ kind, tab }: { kind: VodKind; tab: 1 | 2 }) {
  const app = useApp();
  const client = app.client!;
  const key = client.accountKey + kind;
  const w = words[kind];
  useProgressVersion();
  const mem = memory.get(key);
  const [data, setData] = useState<VodData | null>(peekVod(client, kind) ?? null);
  const [loading, setLoading] = useState(!data);
  const [error, setError] = useState('');
  const [sel, setSel] = useState(mem?.sel ?? 'all');
  const [mode, setMode] = useState<GroupMode>(mem?.mode ?? 'countries');
  const [open, setOpen] = useState<string[]>(mem?.open ?? []);
  const [layout, setLayout] = useState<Layout>(mem?.layout ?? app.settings.vodLayout);
  const [pinOpen, setPinOpen] = useState(false);
  const [year, setYear] = useState<number | null>(mem?.year ?? null);
  const [cursor, setCursor] = useState(mem?.cursor ?? 0);
  const [query, setQuery] = useState('');
  const [picking, setPicking] = useState(false);
  const lastFocus = useRef<string | null>(mem?.focus ?? null);
  const openItem = useOpenItem();

  async function load(force = false) {
    setLoading(true);
    setError('');
    try {
      setData(await loadVod(client, kind, force));
    } catch (e) {
      setError(e instanceof XtreamError ? e.message : `${tr(w.error)} ${tr('Verifique a ligação à internet e tente de novo.')}`);
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    if (!data) void load();
  }, []);

  const snapshot = { sel, mode, open, layout, year, cursor };
  const snap = useRef(snapshot);
  snap.current = snapshot;
  useEffect(() => {
    memory.set(key, { ...snapshot, focus: lastFocus.current });
  });
  // Ao sair (ex.: abrir detalhes) guarda também onde estava o foco.
  useEffect(
    () => () => {
      memory.set(key, { ...snap.current, focus: lastFocus.current });
    },
    [],
  );

  useBack(() => false);

  const allowed = useAllowed(data?.items ?? [], data?.categories);
  const countries = loadVodCountries(app.profile.id);
  const lockKey = `${allowed.hidden}|${app.profile.id}|${countries.codes.join(',')}|${countries.limit}`;
  const view = useMemo(() => applyVodCountries(allowed.items, allowed.categories, countries), [data, lockKey]);
  const all = view.items;
  const counts = useMemo(() => countBy(all), [data, lockKey]);
  const groups = useMemo(() => buildGroups(view.categories, counts, mode), [data, counts, mode, lockKey]);
  const years = useMemo(() => Array.from(new Set(all.map((i) => i.year).filter(Boolean))).sort((a, b) => b - a), [data, lockKey]);
  const fraction = (i: VodItem) => app.progress?.fraction(i) ?? 0;

  const browsing = sel === 'all' && !query.trim() && year === null && layout === 'grid';
  const filtered = useMemo(() => {
    let list = all;
    if (query.trim()) return searchByName(list, query, 300);
    if (sel.startsWith('cat:')) list = list.filter((i) => i.categoryId === sel.slice(4));
    if (year !== null) list = list.filter((i) => i.year === year);
    return list;
  }, [data, sel, query, year, lockKey]);

  const featured = useMemo(() => {
    const liked = new Set(all.filter((i) => fraction(i) > 0).map((i) => i.categoryId));
    return pickFeatured(view.featuredPool, { liked, fraction });
  }, [data, lockKey]);

  // Título em foco nas filas: o painel de cima mostra-o (como a Netflix).
  const [spot, setSpot] = useState<VodItem | null>(null);
  const spotTimer = useRef(0);
  const rowsBox = useTv<HTMLDivElement>({ focusKey: 'vod-rows', trackChildren: true, saveLastFocusedChild: true, scroll: false });
  const inRows = rowsBox.hasFocusedChild;
  useEffect(() => {
    if (inRows) return;
    clearTimeout(spotTimer.current);
    setSpot(null);
  }, [inRows]);
  useEffect(() => () => clearTimeout(spotTimer.current), []);
  const spotEl = useRef<HTMLElement | null>(null);
  // O painel aparece por cima e encolhe a área das filas: a fila em foco volta à vista.
  useEffect(() => {
    if (!spot) return;
    const t = setTimeout(() => {
      try {
        (spotEl.current?.closest('[data-row]') ?? spotEl.current)?.scrollIntoView({ block: 'nearest' });
      } catch {
        // segue
      }
    }, 0);
    return () => clearTimeout(t);
  }, [!!spot]);
  const focusSpot = (it: VodItem, el?: HTMLElement) => {
    spotEl.current = el ?? null;
    clearTimeout(spotTimer.current);
    // Espera o cursor parar: a passar depressa pelas capas não troca nada.
    spotTimer.current = window.setTimeout(() => setSpot(it), 600);
  };

  const libV = useLibraryVersion();
  const rows = useMemo(() => {
    const out: { id: string; title: string; items: VodItem[]; categoryId?: string }[] = [];
    const started = app.progress
      ? (kind === 'movie'
          ? app.progress.entries.filter((e) => e.item.kind === 'movie').map((e) => all.find((i) => i.id === e.item.id))
          : Array.from(new Set(app.progress.entries.filter((e) => e.series).map((e) => e.series!.id))).map((id) => all.find((i) => i.id === id))
        ).filter((i): i is VodItem => !!i && (kind === 'series' || fraction(i) < 0.95))
      : [];
    if (started.length) out.push({ id: 'continue', title: tr('Continuar a ver'), items: started.slice(0, 20) });
    // Gosto deste perfil, a partir do que já começou a ver (mais recente primeiro).
    const history = started.map((i, k) => ({ id: i.id, categoryId: i.categoryId, at: -k }));
    const seen = new Set(history.map((h) => h.id));
    const affinity = categoryAffinity(history);
    const picked = pickedForYou(all, affinity, seen);
    if (picked.length >= 5) out.push({ id: 'foryou', title: tr('Escolhidos para si'), items: picked });
    if (started[0]) {
      const because = becauseYouWatched(started[0], all, seen);
      if (because.length >= 4) out.push({ id: 'because', title: tr('Porque viu {0}', started[0].name), items: because });
    }
    const mine = (app.library?.myList ?? []).filter((m) => m.kind === kind).map((m) => all.find((i) => i.id === m.id)).filter((i): i is VodItem => !!i);
    if (mine.length) out.push({ id: 'mylist', title: tr('A minha lista'), items: mine.slice(0, 20) });
    if (all.some((i) => i.added > 0)) out.push({ id: 'new', title: tr('Novidades'), items: all.slice().sort((a, b) => b.added - a.added).slice(0, 20) });
    const rated = all.filter((i) => ratingOf(i) > 0).sort((a, b) => ratingOf(b) - ratingOf(a));
    if (rated.length >= 5) out.push({ id: 'top', title: tr('Mais bem avaliados'), items: rated.slice(0, 20) });
    const byCat = new Map<string, VodItem[]>();
    for (const i of all) {
      const l = byCat.get(i.categoryId);
      if (l) {
        if (l.length < 20) l.push(i);
      } else byCat.set(i.categoryId, [i]);
    }
    for (const c of sortByAffinity(view.categories, affinity)) {
      const l = byCat.get(c.id);
      if (!l) continue;
      out.push({ id: 'c' + c.id, title: cleanCategoryName(c.name), items: l, categoryId: c.id });
      if (out.length >= 24) break;
    }
    return out;
  }, [data, lockKey, app.progress?.entries, libV]);

  // Foco ao abrir: onde estava (ex.: ao voltar dos detalhes) ou o destaque.
  useEffect(() => {
    if (loading || !data) return;
    const t = setTimeout(() => {
      if (!browsing) return setFocus('vod-grid');
      setFocus(lastFocus.current ?? (featured.length ? 'hero-play' : rows.length ? `row-${rows[0].id}` : 'side-all'));
    }, 0);
    return () => clearTimeout(t);
  }, [loading, !!data]);

  const choose = (s: string) => {
    setSel(s);
    setQuery('');
    setCursor(0);
    lastFocus.current = null;
  };

  const catName = sel.startsWith('cat:') ? cleanCategoryName(data?.categories.find((c) => c.id === sel.slice(4))?.name ?? '') : '';
  const title = query.trim() ? tr('Resultados para "{0}"', query.trim()) : catName || tr(w.all);

  const grid = (
    <VirtualGrid
      focusKey="vod-grid"
      items={filtered}
      cols={layout === 'grid' ? 6 : 1}
      rowHeight={layout === 'grid' ? POSTER_H + 24 : 84}
      cursor={Math.min(cursor, Math.max(0, filtered.length - 1))}
      setCursor={setCursor}
      onOpen={(i) => {
        lastFocus.current = 'vod-grid';
        openItem(filtered[i]);
      }}
      render={(it, _i, active) =>
        layout === 'grid' ? (
          <div className="flex justify-center pt-2">
            <div style={{ ...focusFrame(active), width: POSTER_W, height: POSTER_H }}>
              <PosterArt item={it} progress={fraction(it)} />
            </div>
          </div>
        ) : (
          <div className="flex items-center h-full px-3 rounded-xl" style={{ background: active ? 'var(--c-primary-32)' : 'transparent' }}>
            <PosterArt item={{ ...it, name: '', rating: '' }} width={48} height={72} />
            <div className="ml-4 flex-1 min-w-0">
              <div className="text-[16px] ellipsis">{it.name}</div>
              <Meta className="text-[13px] text-muted" parts={[it.year || '']} rating={ratingOf(it)} />
            </div>
            <Icon name="chevron_right" size={24} />
          </div>
        )
      }
    />
  );

  return (
    <>
      <CategorySidebar
        searchLabel={tr(w.search)}
        query={query}
        onQuery={(v) => {
          setQuery(v);
          setCursor(0);
        }}
        shortcuts={
          <>
            <SideNavItem focusKey="side-all" icon="apps" label={tr('Todas as categorias')} selected={sel === 'all' && !query} onPress={() => choose('all')} />
            {allowed.hidden > 0 && app.parental.hasPin && !app.profile.kids && <SideNavItem icon="lock" label={tr('Desbloquear ({0} grupos)', allowed.hidden)} selected={false} onPress={() => setPinOpen(true)} />}
          </>
        }
        groups={groups}
        mode={mode}
        onMode={setMode}
        open={open}
        onOpen={setOpen}
        selected={!query && sel.startsWith('cat:') ? sel.slice(4) : null}
        onSelect={(id) => choose('cat:' + id)}
      />
      <div className="w-px mx-4 bg-line" />
      <div className="flex-1 min-w-0 flex flex-col">
        <CatalogTopBar tab={tab} onRefresh={() => void load(true)} updated={data ? tr('Atualizado às {0}', formatTime(data.at)) : ''} />
        <div className="mt-5 flex items-center">
          <div className="flex-1 min-w-0">
            <div className="text-[26px] font-bold leading-tight ellipsis">{title}</div>
            {!browsing && <div className="mt-1 text-[14px] text-muted">{filtered.length} títulos</div>}
          </div>
          <Button variant="outlined" icon="calendar_today" label={tr('Ano: {0}', year ?? tr('Todos'))} onPress={() => setPicking(true)} />
          <div className="w-2" />
          <Segmented<Layout>
            className="w-[260px]"
            value={layout}
            onChange={(l) => {
              setLayout(l);
              app.setSettings({ ...app.settings, vodLayout: l });
              setCursor(0);
            }}
            options={[
              { value: 'grid', label: tr('Mosaico'), icon: 'grid_view' },
              { value: 'list', label: tr('Lista'), icon: 'view_list' },
            ]}
          />
        </div>
        {loading ? (
          <SkeletonPosters text={tr(w.loading)} />
        ) : error ? (
          <ErrorCard message={error} onRetry={() => void load(true)} />
        ) : !all.length ? (
          <div className="flex-1 flex items-center justify-center text-[16px] text-muted">{tr(w.empty)}</div>
        ) : browsing ? (
          <>
          {spot && inRows && <Spotlight item={spot} kind={kind} />}
          <div className="flex-1 min-h-0 overflow-y-auto">
            {featured.length > 0 && <Hero items={featured} kind={kind} onFocusKey={(k) => (lastFocus.current = k)} />}
            <FocusContext.Provider value={rowsBox.focusKey}>
            <div ref={rowsBox.ref}>
            {rows.map((r, ri) => (
              <LazyRow key={r.id} eager={ri < 2 || lastFocus.current === `row-${r.id}`}>
              <PosterRow id={r.id} title={r.title} onMore={r.categoryId ? () => choose('cat:' + r.categoryId) : undefined}>
                {r.items.map((it) => (
                  <PosterCard
                    key={it.id}
                    item={it}
                    progress={fraction(it)}
                    onFocus={(el) => focusSpot(it, el)}
                    onPress={() => {
                      lastFocus.current = `row-${r.id}`;
                      openItem(it);
                    }}
                  />
                ))}
              </PosterRow>
              </LazyRow>
            ))}
            </div>
            </FocusContext.Provider>
            <div className="h-6" />
          </div>
          </>
        ) : filtered.length ? (
          <div className="mt-3 flex-1 min-h-0">{grid}</div>
        ) : (
          <div className="flex-1 flex items-center justify-center text-[16px] text-muted">{tr('Nada encontrado.')}</div>
        )}
      </div>
      {pinOpen && (
        <PinDialog
          title={tr('Desbloquear grupos')}
          text={tr('Os grupos bloqueados ficam à vista até fechar a app.')}
          onClose={() => {
            setPinOpen(false);
            setFocus('side-all');
          }}
          onSubmit={(pin) => {
            if (!app.parental.unlock(pin)) return false;
            setPinOpen(false);
            setTimeout(() => setFocus('side-all'), 0);
            return true;
          }}
        />
      )}
      {picking && (
        <YearPicker
          years={years}
          value={year}
          onClose={() => {
            setPicking(false);
            setFocus('vod-grid');
          }}
          onPick={(y) => {
            setYear(y);
            setCursor(0);
            setPicking(false);
            setTimeout(() => setFocus(y === null && sel === 'all' ? 'hero-play' : 'vod-grid'), 0);
          }}
        />
      )}
    </>
  );
}
