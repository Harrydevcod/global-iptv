import { useEffect, useMemo, useRef, useState } from 'react';
import { useApp, useLibraryVersion } from '../app/state';
import { useBack } from '../app/back';
import {
  categoryCountry,
  categoryGenre,
  cleanCategoryName,
  compareCountries,
  genreLabels,
  genreOrder,
  type CategoryCountry,
  type CategoryGenre,
} from '../core/categories';
import { cachedEpg, formatTime, nowAndNext, peekEpg, type EpgProgram } from '../core/epg';
import { searchByName } from '../core/search';
import type { Category, Channel, XtreamClient } from '../core/xtream';
import { XtreamError } from '../core/xtream';
import { wrapUrl } from '../platform/platform';
import { video } from '../player';
import { AppBar } from '../ui/AppBar';
import { Button, Segmented } from '../ui/Button';
import { ChannelLogo } from '../ui/ChannelLogo';
import { FocusContext, setFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import type { IconName } from '../ui/icons';
import { QualityBadge } from '../ui/QualityBadge';
import { designRect } from '../ui/scale';
import { Spinner } from '../ui/Spinner';
import { TextField } from '../ui/TextField';

// "Catálogo Xtream" > TV em direto (xtream_screen.dart + tv/channel_preview.dart):
// barra lateral, lista de canais e pré-visualização à direita.
// 1.º OK pré-visualiza, 2.º OK (ou "Ecrã inteiro") passa a ecrã inteiro sem
// voltar a abrir o canal.

interface Data {
  categories: Category[];
  channels: Channel[];
  at: Date;
}

// Fica em memória enquanto a app está aberta (volta do leitor sem recarregar).
const dataCache = new Map<string, Data>();
const memory = new Map<string, { sel: string; cursor: number; mode: 'countries' | 'genres'; open: string[] }>();

async function loadData(client: XtreamClient): Promise<Data> {
  const [categories, channels] = await Promise.all([client.liveCategories(), client.liveStreams()]);
  return { categories, channels, at: new Date() };
}

/* ---------- barra lateral ---------- */

function SideNavItem({ icon, label, selected, onPress, focusKey }: { icon: IconName; label: string; selected: boolean; onPress(): void; focusKey?: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div
      ref={ref}
      onClick={onPress}
      className="relative flex items-center h-11 rounded-xl pl-4 pr-3 my-[2px]"
      style={{
        background: focused ? '#222b45' : selected ? 'rgba(255,152,0,0.16)' : 'transparent',
        boxShadow: focused ? '0 0 0 3px #fff' : undefined,
      }}
    >
      {selected && <div className="absolute left-[2px] top-[10px] w-1 h-6 rounded-sm bg-accent" />}
      <Icon name={icon} size={22} style={{ color: selected ? '#ff9800' : '#b6bfd3' }} />
      <span className={`ml-3 text-[15px] ellipsis ${selected ? 'font-bold text-white' : 'text-[#dfe4ee]'}`}>{label}</span>
    </div>
  );
}

interface Group {
  id: string;
  label: string;
  code?: string;
  icon?: IconName;
  items: { cat: Category; label: string; count: number }[];
}

function GroupHeader({ g, open, onToggle }: { g: Group; open: boolean; onToggle(): void }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey: `grp-${g.id}`, onEnterPress: onToggle });
  return (
    <div
      ref={ref}
      onClick={onToggle}
      className="flex items-center h-12 rounded-xl px-2"
      style={{ background: focused ? '#222b45' : 'transparent', boxShadow: focused ? '0 0 0 3px #fff' : undefined }}
    >
      {g.code ? (
        <span className="flex-none w-[38px] h-6 flex items-center justify-center rounded-md text-[12px] font-extrabold" style={{ border: '1px solid rgba(255,255,255,0.25)', background: 'rgba(255,255,255,0.06)' }}>
          {g.code}
        </span>
      ) : (
        <Icon name={g.icon ?? 'public'} size={24} className="flex-none" style={{ color: '#dfe4ee' }} />
      )}
      <span className="ml-4 flex-1 text-[15px] font-medium ellipsis">
        {g.label} ({g.items.length})
      </span>
      <Icon name={open ? 'expand_less' : 'expand_more'} size={22} />
    </div>
  );
}

function CategoryItem({ label, count, selected, onPress }: { label: string; count: number; selected: boolean; onPress(): void }) {
  const { ref, focused } = useTv<HTMLDivElement>({ onEnterPress: onPress });
  return (
    <div
      ref={ref}
      onClick={onPress}
      className="relative flex items-center h-10 rounded-xl pl-[58px] pr-3"
      style={{ background: focused ? '#222b45' : selected ? 'rgba(255,152,0,0.16)' : 'transparent', boxShadow: focused ? '0 0 0 3px #fff' : undefined }}
    >
      {selected && <div className="absolute left-[44px] top-[10px] w-1 h-5 rounded-sm bg-accent" />}
      <span className={`flex-1 text-[14px] ellipsis ${selected ? 'font-bold text-white' : 'text-[#dfe4ee]'}`}>{label}</span>
      <span className="ml-2 text-[13px] text-muted">{count}</span>
    </div>
  );
}

/* ---------- lista de canais (virtual: um só elemento focável) ---------- */

const ROW = 72;

function useNow(ch: Channel | undefined, client: XtreamClient, load: boolean): EpgProgram | null {
  const [p, setP] = useState<EpgProgram | null>(() => (ch ? nowAndNext(peekEpg(ch.id) ?? [], new Date())[0] : null));
  useEffect(() => {
    if (!ch) return;
    const hit = peekEpg(ch.id);
    if (hit) return setP(nowAndNext(hit, new Date())[0]);
    setP(null);
    if (!load) return;
    let alive = true;
    void cachedEpg(ch.id, () => client.shortEpg(ch.id)).then((list) => alive && setP(nowAndNext(list, new Date())[0]));
    return () => {
      alive = false;
    };
  }, [ch?.id, load]);
  return p;
}

function ChannelRow({ ch, top, cursor, focused, previewing, favorite, client, loadEpg, onClick }: {
  ch: Channel;
  top: number;
  cursor: boolean;
  focused: boolean;
  previewing: boolean;
  favorite: boolean;
  client: XtreamClient;
  loadEpg: boolean;
  onClick(): void;
}) {
  const now = useNow(ch, client, loadEpg);
  const active = cursor && focused;
  return (
    <div
      onClick={onClick}
      className="absolute left-0 w-full flex items-center pl-6 pr-4"
      style={{
        top,
        height: ROW,
        background: active ? 'rgba(167,124,255,0.32)' : previewing ? 'rgba(255,152,0,0.16)' : cursor ? 'rgba(255,255,255,0.05)' : 'transparent',
      }}
    >
      <ChannelLogo url={ch.logo} size={40} />
      <div className="ml-4 flex-1 min-w-0">
        <div className="flex items-center">
          <span className="text-[16px] ellipsis">{ch.name}</span>
          <QualityBadge title={ch.name} />
        </div>
        {now && (
          <div className="mt-[2px] text-[13px] text-muted ellipsis">
            {formatTime(now.start)} {now.title}
          </div>
        )}
      </div>
      <Icon name={favorite ? 'star' : 'star_border'} size={24} className="ml-3 flex-none" style={{ color: favorite ? '#ffb74d' : '#e6e1e5' }} />
    </div>
  );
}

function ChannelList({ items, cursor, setCursor, previewId, onOk, onFavorite, client }: {
  items: Channel[];
  cursor: number;
  setCursor(i: number): void;
  previewId: string | null;
  onOk(i: number): void;
  onFavorite(i: number): void;
  client: XtreamClient;
}) {
  useLibraryVersion();
  const { library } = useApp();
  const [height, setHeight] = useState(560);
  const [top, setTop] = useState(0);
  const [idle, setIdle] = useState(true);
  const state = useRef({ cursor, n: items.length });
  state.current = { cursor, n: items.length };

  const { ref, focused } = useTv<HTMLDivElement>({
    focusKey: 'channel-list',
    scroll: false,
    onEnterPress: () => state.current.n && onOk(state.current.cursor),
    onArrowPress: (dir) => {
      const { cursor: c, n } = state.current;
      if (dir === 'up' && c > 0) return setCursor(c - 1), false;
      if (dir === 'down' && c < n - 1) return setCursor(c + 1), false;
      return true;
    },
  });

  useEffect(() => {
    if (ref.current) setHeight(ref.current.clientHeight);
  }, []);

  // Mantém o cursor à vista.
  useEffect(() => {
    const visible = Math.max(1, Math.floor(height / ROW));
    setTop((t) => {
      if (cursor < t) return cursor;
      if (cursor >= t + visible) return cursor - visible + 1;
      return Math.min(t, Math.max(0, items.length - visible));
    });
    // Guia só quando a lista pára (não pedir 15 000 guias a descer).
    setIdle(false);
    const id = setTimeout(() => setIdle(true), 450);
    return () => clearTimeout(id);
  }, [cursor, height, items.length]);

  // Teclas extra: CH± salta uma página; vermelho/F marca favorito.
  useEffect(() => {
    if (!focused) return;
    const onKey = (e: KeyboardEvent) => {
      const page = Math.max(1, Math.floor(height / ROW));
      const { cursor: c, n } = state.current;
      if (e.keyCode === 427 || e.keyCode === 33) setCursor(Math.max(0, c - page));
      else if (e.keyCode === 428 || e.keyCode === 34) setCursor(Math.min(n - 1, c + page));
      else if (e.keyCode === 403 || e.key === 'f') onFavorite(c);
      else return;
      e.preventDefault();
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [focused, height]);

  const visible = Math.ceil(height / ROW) + 1;
  const rows = items.slice(top, top + visible);
  return (
    <div
      ref={ref}
      className="relative h-full overflow-hidden"
    >
      {rows.map((ch, k) => {
        const i = top + k;
        return (
          <ChannelRow
            key={ch.id + ':' + i}
            ch={ch}
            top={k * ROW}
            cursor={i === cursor}
            focused={focused}
            previewing={ch.id === previewId}
            favorite={!!library?.isFavorite(ch.id)}
            client={client}
            loadEpg={idle}
            onClick={() => {
              setCursor(i);
              onOk(i);
            }}
          />
        );
      })}
      {items.length > visible && (
        <div className="absolute right-0 w-[3px] rounded-sm bg-[rgba(255,255,255,0.25)]" style={{ top: (top / items.length) * height, height: Math.max(24, (visible / items.length) * height) }} />
      )}
    </div>
  );
}

/* ---------- pré-visualização ---------- */

function Preview({ channel, client, onFull, onClose }: { channel: Channel | null; client: XtreamClient; onFull(): void; onClose(): void }) {
  const app = useApp();
  const box = useRef<HTMLDivElement>(null);
  const [buffering, setBuffering] = useState(true);
  const [error, setError] = useState('');
  const now = useNow(channel ?? undefined, client, true);

  useEffect(() => {
    if (!channel || !box.current) return;
    setError('');
    setBuffering(true);
    const reused = video.play(wrapUrl(client.liveUrl(channel, app.settings.format)), designRect(box.current), {
      onFirstFrame: () => setBuffering(false),
      onBuffering: setBuffering,
      onError: (m) => {
        setError(m);
        setBuffering(false);
      },
    });
    if (reused) setBuffering(false);
  }, [channel?.id]);

  if (!channel) {
    return (
      <div className="h-[245px] rounded-[14px] bg-surface flex flex-col items-center justify-center">
        <Icon name="smart_display" size={48} />
        <div className="mt-4 text-[15px]">Escolha um canal para pré-visualizar</div>
      </div>
    );
  }
  return (
    <div>
      <div ref={box} className="relative h-[245px] rounded-[14px] overflow-hidden flex items-center justify-center" style={{ border: '1px solid rgba(255,255,255,0.13)' }}>
        {buffering && !error && <Spinner />}
        {error && (
          <div className="px-6 text-center bg-[rgba(9,14,28,0.85)] rounded-xl py-4">
            <Icon name="error_outline" size={28} style={{ color: '#ff8a80' }} />
            <div className="mt-2 text-[14px]">{error}</div>
          </div>
        )}
      </div>
      <div className="mt-4 flex items-center">
        <ChannelLogo url={channel.logo} size={36} />
        <span className="ml-3 text-[18px] font-bold ellipsis">{channel.name}</span>
        <QualityBadge title={channel.name} />
      </div>
      {now && (
        <div className="mt-2 text-[14px] text-muted ellipsis">
          Agora: {now.title} · {formatTime(now.start)}–{formatTime(now.end)}
        </div>
      )}
      <div className="mt-4 flex">
        <Button focusKey="preview-full" icon="fullscreen" label="Ecrã inteiro" onPress={onFull} />
        <div className="w-3" />
        <Button variant="outlined" icon="close" label="Fechar" onPress={onClose} />
      </div>
      <div className="mt-3 text-[13px] text-muted">OK de novo no mesmo canal também abre em ecrã inteiro.</div>
    </div>
  );
}

/* ---------- ecrã ---------- */

function Placeholder({ icon, title, text }: { icon: IconName; title: string; text: string }) {
  return (
    <div className="h-full flex flex-col items-center justify-center text-center">
      <Icon name={icon} size={56} style={{ color: '#a77cff' }} />
      <div className="mt-4 text-[22px] font-bold">{title}</div>
      <div className="mt-2 text-[15px] text-muted max-w-[460px]">{text}</div>
    </div>
  );
}

export function Catalog({ tab: initialTab }: { tab: 0 | 1 | 2; search?: boolean }) {
  const app = useApp();
  const client = app.client!;
  const key = client.accountKey;
  useLibraryVersion();
  const mem = memory.get(key);
  const [tab, setTab] = useState<0 | 1 | 2>(initialTab);
  const [data, setData] = useState<Data | null>(dataCache.get(key) ?? null);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(!data);
  const [sel, setSel] = useState(mem?.sel ?? 'all');
  const [cursor, setCursor] = useState(mem?.cursor ?? 0);
  const [mode, setMode] = useState<'countries' | 'genres'>(mem?.mode ?? 'countries');
  const [open, setOpen] = useState<string[]>(mem?.open ?? []);
  const [query, setQuery] = useState('');
  const [preview, setPreview] = useState<Channel | null>(null);
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true, scroll: false });

  async function load(force = false) {
    if (!force && dataCache.get(key)) return;
    setLoading(true);
    setError('');
    try {
      const d = await loadData(client);
      dataCache.set(key, d);
      setData(d);
    } catch (e) {
      setError(e instanceof XtreamError ? e.message : 'Não foi possível carregar os canais. Verifique a ligação à internet e tente de novo.');
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    void load();
  }, []);

  useEffect(() => {
    memory.set(key, { sel, cursor, mode, open });
  }, [sel, cursor, mode, open]);

  // Contagem de canais por categoria e grupos (países ou tipos).
  const counts = useMemo(() => {
    const m = new Map<string, number>();
    for (const c of data?.channels ?? []) m.set(c.categoryId, (m.get(c.categoryId) ?? 0) + 1);
    return m;
  }, [data]);

  const groups = useMemo<Group[]>(() => {
    const cats = (data?.categories ?? []).filter((c) => counts.get(c.id));
    if (mode === 'countries') {
      const by = new Map<string, { country: CategoryCountry; items: Group['items'] }>();
      for (const cat of cats) {
        const country = categoryCountry(cat.name);
        const id = country.code || 'other';
        if (!by.has(id)) by.set(id, { country, items: [] });
        by.get(id)!.items.push({ cat, label: cleanCategoryName(cat.name), count: counts.get(cat.id) ?? 0 });
      }
      return Array.from(by.entries())
        .sort((a, b) => compareCountries(a[1].country, b[1].country))
        .map(([id, v]) => ({ id: 'c' + id, label: v.country.name, code: v.country.code || undefined, icon: 'public' as IconName, items: v.items }));
    }
    const by = new Map<CategoryGenre, Group['items']>();
    for (const cat of cats) {
      const g = categoryGenre(cat.name);
      if (!by.has(g)) by.set(g, []);
      by.get(g)!.push({ cat, label: cat.name, count: counts.get(cat.id) ?? 0 });
    }
    return genreOrder.filter((g) => by.has(g)).map((g) => ({ id: 'g' + g, label: genreLabels[g], icon: 'category' as IconName, items: by.get(g)! }));
  }, [data, counts, mode]);

  const items = useMemo<Channel[]>(() => {
    const all = data?.channels ?? [];
    if (query.trim()) return searchByName(all, query, 300);
    if (sel === 'fav') {
      const ids = new Set(app.library?.favorites.map((f) => f.id));
      return all.filter((c) => ids.has(c.id));
    }
    if (sel === 'recent') {
      const byId = new Map(all.map((c) => [c.id, c]));
      return (app.library?.recents ?? []).map((r) => byId.get(r.id)).filter((c): c is Channel => !!c);
    }
    if (sel.startsWith('cat:')) return all.filter((c) => c.categoryId === sel.slice(4));
    return all;
  }, [data, sel, query, sel === 'fav' ? app.library?.favorites : null]);

  const safeCursor = Math.min(cursor, Math.max(0, items.length - 1));

  const title = query.trim()
    ? `Resultados para "${query.trim()}"`
    : sel === 'fav'
      ? 'Favoritos'
      : sel === 'recent'
        ? 'Recentes'
        : sel.startsWith('cat:')
          ? cleanCategoryName(data?.categories.find((c) => c.id === sel.slice(4))?.name ?? '')
          : 'Todos os canais';

  // Ao voltar do leitor, o cursor fica no último canal visto.
  useEffect(() => {
    if (loading) return;
    const i = items.findIndex((c) => c.id === app.settings.lastChannel);
    if (i >= 0) setCursor(i);
  }, [loading]);

  // Foco inicial: o canal onde estava (ou o primeiro).
  useEffect(() => {
    if (loading || tab !== 0) return;
    const t = setTimeout(() => setFocus(items.length ? 'channel-list' : 'side-all'), 0);
    return () => clearTimeout(t);
  }, [loading, tab]);

  const choose = (s: string) => {
    setSel(s);
    setQuery('');
    setCursor(0);
  };

  const closePreview = () => {
    video.stop();
    setPreview(null);
    setFocus('channel-list');
  };

  const fullScreen = (i: number) => {
    app.push({ name: 'player', channels: items, index: i });
  };

  const onOk = (i: number) => {
    const ch = items[i];
    if (!ch) return;
    if (preview?.id === ch.id) return fullScreen(i);
    setPreview(ch);
  };

  const onFavorite = (i: number) => {
    const ch = items[i];
    if (!ch || !app.library) return;
    const on = app.library.toggleFavorite(ch);
    app.toast(on ? `${ch.name} adicionado aos favoritos.` : `${ch.name} removido dos favoritos.`);
  };

  useBack(() => {
    if (preview) {
      closePreview();
      return true;
    }
    video.stop();
    return false;
  });

  const tabs = (
    <Segmented<0 | 1 | 2>
      className="w-[380px]"
      focusPrefix="tab"
      value={tab}
      onChange={(v) => {
        if (v !== 0 && preview) closePreview();
        setTab(v);
      }}
      options={[
        { value: 0 as const, label: 'TV em direto' },
        { value: 1 as const, label: 'Filmes' },
        { value: 2 as const, label: 'Séries' },
      ]}
    />
  );

  const updated = data ? `Atualizado às ${formatTime(data.at)}` : '';

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="w-full h-full flex flex-col">
        <AppBar title="Catálogo Xtream" onBack={app.back} />
        <div className="flex-1 flex min-h-0" style={{ padding: '24px 24px 24px 24px' }}>
          {/* Barra lateral */}
          <div className="w-[280px] flex-none flex flex-col min-h-0">
            <TextField dense icon="search" label="Pesquisar canais" value={query} onChange={(v) => { setQuery(v); setCursor(0); setTab(0); }} />
            <div className="mt-3">
              <SideNavItem focusKey="side-all" icon="live_tv" label="Todos os canais" selected={sel === 'all' && !query} onPress={() => choose('all')} />
              <SideNavItem icon="star" label="Favoritos" selected={sel === 'fav' && !query} onPress={() => choose('fav')} />
              <SideNavItem icon="history" label="Recentes" selected={sel === 'recent' && !query} onPress={() => choose('recent')} />
            </div>
            <div className="my-3 h-px bg-line" />
            <Segmented<'countries' | 'genres'>
              value={mode}
              onChange={setMode}
              options={[
                { value: 'countries' as const, label: 'Países', icon: 'public' },
                { value: 'genres' as const, label: 'Tipos', icon: 'category' },
              ]}
            />
            <div className="mt-3 flex-1 min-h-0 overflow-y-auto pr-1">
              {groups.map((g) => {
                const isOpen = open.includes(g.id);
                return (
                  <div key={g.id}>
                    <GroupHeader g={g} open={isOpen} onToggle={() => setOpen((o) => (isOpen ? o.filter((x) => x !== g.id) : [...o, g.id]))} />
                    {isOpen &&
                      g.items.map((it) => (
                        <CategoryItem key={it.cat.id} label={it.label} count={it.count} selected={!query && sel === 'cat:' + it.cat.id} onPress={() => choose('cat:' + it.cat.id)} />
                      ))}
                  </div>
                );
              })}
            </div>
          </div>
          <div className="w-px mx-4 bg-line" />
          {/* Conteúdo */}
          <div className="flex-1 min-w-0 flex flex-col">
            <div className="flex items-center">
              {tabs}
              <div className="w-4" />
              {tab === 0 && (
                <Button
                  variant="text"
                  icon="refresh"
                  label="Atualizar agora"
                  onPress={() => {
                    void load(true);
                  }}
                />
              )}
              <div className="flex-1" />
              {tab === 0 && updated && <span className="text-[13px] text-muted">{updated}</span>}
            </div>
            {tab !== 0 ? (
              <Placeholder
                icon={tab === 1 ? 'movie' : 'video_library'}
                title={tab === 1 ? 'Filmes' : 'Séries'}
                text="Esta secção chega na próxima versão da app Samsung, igual à da Android TV (destaques, filas, detalhes e continuar a ver)."
              />
            ) : loading ? (
              <div className="flex-1 flex flex-col items-center justify-center">
                <Spinner />
                <div className="mt-4 text-[15px] text-muted">A carregar canais…</div>
              </div>
            ) : error ? (
              <div className="flex-1 flex items-center justify-center">
                <div className="w-[460px] rounded-[14px] bg-surface p-6">
                  <Icon name="error_outline" size={32} style={{ color: '#ff8a80' }} />
                  <div className="mt-3 text-[18px] font-bold">Não foi possível carregar</div>
                  <div className="mt-2 text-[14px] text-muted">{error}</div>
                  <div className="mt-5">
                    <Button focusKey="retry" icon="refresh" label="Tentar novamente" onPress={() => void load(true)} />
                  </div>
                </div>
              </div>
            ) : (
              <>
                <div className="mt-5 flex items-start">
                  <div className="flex-1 min-w-0">
                    <div className="text-[26px] font-bold leading-tight ellipsis">{title}</div>
                    <div className="mt-1 text-[14px] text-muted">{items.length} canais</div>
                  </div>
                  <Button variant="tonal" icon="grid_view" label="Guia de TV" onPress={() => app.toast('A grelha "Guia de TV" chega na próxima versão.')} />
                </div>
                <div className="mt-4 flex-1 min-h-0 flex">
                  <div className="w-[465px] flex-none h-full">
                    {items.length ? (
                      <ChannelList items={items} cursor={safeCursor} setCursor={setCursor} previewId={preview?.id ?? null} onOk={onOk} onFavorite={onFavorite} client={client} />
                    ) : (
                      <div className="pt-10 text-center text-[15px] text-muted">
                        {sel === 'fav' ? 'Ainda não tem favoritos. Carregue no botão vermelho num canal para o marcar.' : 'Sem canais aqui.'}
                      </div>
                    )}
                  </div>
                  <div className="w-5" />
                  <div className="flex-1 min-w-0">
                    <Preview channel={preview} client={client} onFull={() => fullScreen(Math.max(0, items.findIndex((c) => c.id === preview?.id)))} onClose={closePreview} />
                  </div>
                </div>
              </>
            )}
          </div>
        </div>
      </div>
    </FocusContext.Provider>
  );
}
