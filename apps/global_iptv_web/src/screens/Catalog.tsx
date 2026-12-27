import { ReceivedNote } from '../ui/ReceivedNote';
import { liveReturn } from '../core/liveReturn';
import { useEffect, useMemo, useRef, useState } from 'react';
import { pickVersion } from '../core/quality';
import { logError } from '../core/errorLog';
import { useAllowed, useApp, useLibraryVersion } from '../app/state';
import { PinDialog } from '../ui/PinDialog';
import { useBack } from '../app/back';
import { cleanCategoryName } from '../core/categories';
import { cachedEpg, formatTime, nowAndNext, peekEpg, type EpgProgram } from '../core/epg';
import { searchByName } from '../core/search';
import type { Channel, LiveFormat, XtreamClient } from '../core/xtream';
import { avplayAvailable } from '../player/avplay';
import { loadLive, peekLive, type LiveData } from '../core/liveCache';
import { XtreamError } from '../core/xtream';
import { platform, wrapUrl } from '../platform/platform';
import { video } from '../player';
import { AppBar } from '../ui/AppBar';
import { Button } from '../ui/Button';
import { ChannelLogo } from '../ui/ChannelLogo';
import { FocusContext, setFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import { QualityBadge } from '../ui/QualityBadge';
import { designRect } from '../ui/scale';
import { Spinner } from '../ui/Spinner';
import { buildGroups, CategorySidebar, countBy, SideNavItem, type GroupMode } from '../ui/CategorySidebar';
import { VodTab } from './VodBrowse';
import { CatalogTopBar, ErrorCard } from '../ui/CatalogParts';
import { tr } from '../i18n';
import type { IconName } from '../ui/icons';

// "Catálogo Xtream" > TV em direto (xtream_screen.dart + tv/channel_preview.dart):
// barra lateral, lista de canais e pré-visualização à direita.
// 1.º OK pré-visualiza, 2.º OK (ou "Ecrã inteiro") passa a ecrã inteiro sem
// voltar a abrir o canal.

const memory = new Map<string, { sel: string; cursor: number; mode: GroupMode; open: string[] }>();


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
    void cachedEpg(ch.id, () => client.shortEpg(ch)).then((list) => alive && setP(nowAndNext(list, new Date())[0]));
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
        background: active ? 'var(--c-primary-32)' : previewing ? 'var(--c-primary-20)' : cursor ? 'var(--c-white-05)' : 'transparent',
      }}
    >
      <ChannelLogo url={ch.logo} name={ch.name} size={40} />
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
      <Icon name={favorite ? 'star' : 'star_border'} size={24} className="ml-3 flex-none" style={{ color: favorite ? 'var(--c-accent-soft)' : 'var(--c-ink)' }} />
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
        <div className="absolute right-0 w-[3px] rounded-sm bg-[var(--c-white-25)]" style={{ top: (top / items.length) * height, height: Math.max(24, (visible / items.length) * height) }} />
      )}
    </div>
  );
}

/* ---------- pré-visualização ---------- */

function Preview({ channel, list, client, onFull, onClose }: { channel: Channel | null; list: Channel[]; client: XtreamClient; onFull(): void; onClose(): void }) {
  const app = useApp();
  const box = useRef<HTMLDivElement>(null);
  const [buffering, setBuffering] = useState(true);
  const [error, setError] = useState('');
  const now = useNow(channel ?? undefined, client, true);

  useEffect(() => {
    if (!channel || !box.current) return;
    setError('');
    setBuffering(true);
    const target = pickVersion(channel, list, app.settings.quality);
    // Na TV a pré-visualização pede HLS (o aparelho toca-o sem gastar memória
    // da app); se o servidor não o tiver, volta ao formato escolhido.
    const light: LiveFormat = (avplayAvailable() || platform === 'webos') && !target.url ? 'm3u8' : app.settings.format;
    let tries = 0;
    const open = (format: LiveFormat): boolean =>
      video.play(wrapUrl(client.liveUrl(target, format)), designRect(box.current!), {
        onFirstFrame: () => setBuffering(false),
        onBuffering: setBuffering,
        onError: (m) => {
          if (format !== app.settings.format && tries++ === 0) {
            logError('pré-visualização HLS', m);
            open(app.settings.format);
            return;
          }
          logError('pré-visualização', m);
          setError(m);
          setBuffering(false);
        },
      }, { latency: app.settings.latency, preview: true });
    // Só abre quando o cursor pára (descer a lista abria um vídeo por canal
    // e o servidor recusava/abrandava com tantas ligações).
    const t = setTimeout(() => {
      const reused = open(light);
      if (reused) setBuffering(false);
    }, 400);
    return () => clearTimeout(t);
  }, [channel?.id]);

  if (!channel) {
    return (
      <div className="h-[290px] rounded-[14px] bg-surface flex flex-col items-center justify-center">
        <Icon name="smart_display" size={48} />
        <div className="mt-4 text-[15px]">{tr('Escolha um canal para pré-visualizar')}</div>
      </div>
    );
  }
  return (
    <div>
      {/* O vídeo (buraco no fundo) com os botões por cima, em baixo. */}
      <div ref={box} className="relative h-[290px] overflow-hidden" style={{ outline: '1px solid var(--c-white-13)' }}>
        {buffering && !error && (
          <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center">
            <Spinner />
          </div>
        )}
        {error && (
          <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center">
            <div className="mx-6 px-6 text-center bg-[var(--c-bg-85)] rounded-xl py-4">
              <Icon name="error_outline" size={28} style={{ color: 'var(--c-danger)' }} />
              <div className="mt-2 text-[14px]">{error}</div>
            </div>
          </div>
        )}
        <div className="absolute right-3 bottom-3 flex items-center">
          <VideoButton focusKey="preview-full" icon="fullscreen" label={tr('Ecrã inteiro')} onPress={onFull} />
          <div className="w-2" />
          <VideoButton icon="close" label={tr('Fechar')} onPress={onClose} />
        </div>
      </div>
      <div className="mt-4 flex items-center">
        <ChannelLogo url={channel.logo} name={channel.name} size={36} />
        <span className="ml-3 text-[18px] font-bold ellipsis">{channel.name}</span>
        <QualityBadge title={channel.name} />
      </div>
      {now && (
        <div className="mt-2 text-[14px] text-muted ellipsis">
          <span className="text-[var(--c-dim)]">{tr('Agora')}</span><span className="ml-3 text-[var(--c-ink-2)]">{now.title}</span><span className="ml-3 tabular">{formatTime(now.start)}–{formatTime(now.end)}</span>
        </div>
      )}
      <div className="mt-3 text-[13px] text-muted">{tr('OK de novo no mesmo canal também abre em ecrã inteiro.')}</div>
    </div>
  );
}

/** Botão discreto por cima do vídeo: só o ícone; o nome aparece com o foco. */
function VideoButton({ icon, label, onPress, focusKey }: { icon: IconName; label: string; onPress(): void; focusKey?: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div
      ref={ref}
      onClick={onPress}
      title={label}
      className="h-9 rounded-full flex items-center px-[9px]"
      style={{ background: focused ? 'var(--c-white)' : 'var(--c-black-50)', color: focused ? 'var(--c-on-primary)' : 'var(--c-ink)' }}
    >
      <Icon name={icon} size={18} />
      {focused && <span className="ml-[6px] mr-1 text-[13px] font-semibold whitespace-nowrap">{label}</span>}
    </div>
  );
}

/* ---------- ecrã ---------- */


export function Catalog({ tab }: { tab: 0 | 1 | 2; search?: boolean }) {
  const app = useApp();
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true, scroll: false });
  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="w-full h-full flex flex-col">
        <AppBar title={tab === 0 ? tr('TV em direto') : tab === 1 ? tr('Filmes') : tr('Séries')} onBack={app.back} />
        <div className="relative flex-1 flex min-h-0" style={{ padding: 24 }}>
          {tab === 0 ? <LiveTab /> : <VodTab kind={tab === 1 ? 'movie' : 'series'} tab={tab} />}
        </div>
      </div>
    </FocusContext.Provider>
  );
}

function LiveTab() {
  const app = useApp();
  const client = app.client!;
  const key = client.accountKey;
  const libV = useLibraryVersion();
  const mem = memory.get(key);
  const [data, setData] = useState<LiveData | null>(peekLive(client) ?? null);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(!data);
  const [sel, setSel] = useState(mem?.sel ?? 'all');
  const [cursor, setCursor] = useState(mem?.cursor ?? 0);
  const [mode, setMode] = useState<GroupMode>(mem?.mode ?? 'countries');
  const [open, setOpen] = useState<string[]>(mem?.open ?? ['pinned']);
  const [query, setQuery] = useState('');
  const [preview, setPreview] = useState<Channel | null>(null);
  const [pinOpen, setPinOpen] = useState(false);

  async function load(force = false) {
    if (!force && peekLive(client)) return;
    setLoading(true);
    setError('');
    try {
      setData(await loadLive(client, force));
    } catch (e) {
      setError(e instanceof XtreamError ? e.message : tr('Não foi possível carregar os canais. Verifique a ligação à internet e tente de novo.'));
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

  const allowed = useAllowed(data?.channels ?? [], data?.categories);
  const lockKey = `${allowed.hidden}|${app.profile.id}|${libV}`;
  // Grupos escondidos em "Organizar grupos" saem da lista (menos de Favoritos e Recentes).
  const shown = useMemo(() => {
    const hidden = new Set(app.library?.hiddenGroups ?? []);
    if (!hidden.size) return { items: allowed.items, categories: allowed.categories };
    return { items: allowed.items.filter((c) => !hidden.has(c.categoryId)), categories: allowed.categories.filter((c) => !hidden.has(c.id)) };
  }, [data, lockKey]);
  const counts = useMemo(() => countBy(shown.items), [shown]);
  const groups = useMemo(() => {
    const list = buildGroups(shown.categories, counts, mode);
    const byId = new Map(shown.categories.map((c) => [c.id, c]));
    const pinned = (app.library?.pinnedGroups ?? [])
      .map((id) => byId.get(id))
      .filter((c): c is NonNullable<typeof c> => !!c && !!counts.get(c.id))
      .map((cat) => ({ cat, label: cleanCategoryName(cat.name), count: counts.get(cat.id) ?? 0 }));
    return pinned.length ? [{ id: 'pinned', label: tr('Fixados'), icon: 'star' as const, items: pinned }, ...list] : list;
  }, [shown, counts, mode]);

  const items = useMemo<Channel[]>(() => {
    const all = shown.items;
    if (query.trim()) return searchByName(all, query, 300);
    if (sel === 'fav') {
      const ids = new Set(app.library?.favorites.map((f) => f.id));
      return allowed.items.filter((c) => ids.has(c.id));
    }
    if (sel === 'recent') {
      const byId = new Map(allowed.items.map((c) => [c.id, c]));
      return (app.library?.recents ?? []).map((r) => byId.get(r.id)).filter((c): c is Channel => !!c);
    }
    if (sel.startsWith('cat:')) return all.filter((c) => c.categoryId === sel.slice(4));
    return all;
  }, [shown, sel, query, sel === 'fav' ? app.library?.favorites : null]);

  const safeCursor = Math.min(cursor, Math.max(0, items.length - 1));

  const title = query.trim()
    ? tr('Resultados para "{0}"', query.trim())
    : sel === 'fav'
      ? tr('Favoritos')
      : sel === 'recent'
        ? tr('Recentes')
        : sel.startsWith('cat:')
          ? cleanCategoryName(data?.categories.find((c) => c.id === sel.slice(4))?.name ?? '')
          : tr('Todos os canais');

  // Ao voltar do leitor, o cursor fica no último canal visto.
  useEffect(() => {
    if (loading) return;
    const i = items.findIndex((c) => c.id === app.settings.lastChannel);
    if (i >= 0) setCursor(i);
  }, [loading]);

  // Foco inicial: o canal onde estava (ou o primeiro).
  useEffect(() => {
    if (loading) return;
    const t = setTimeout(() => setFocus(items.length ? 'channel-list' : 'side-all'), 0);
    return () => clearTimeout(t);
  }, [loading]);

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
    liveReturn.pending = true;
    liveReturn.id = items[i]?.id ?? null;
    app.push({ name: 'player', channels: items, index: i });
  };

  // De volta do ecrã inteiro: cursor e pré-visualização no canal que estava a dar.
  useEffect(() => {
    if (loading || !liveReturn.pending) return;
    liveReturn.pending = false;
    const i = items.findIndex((c) => c.id === liveReturn.id);
    if (i < 0) return;
    setCursor(i);
    setPreview(items[i]);
  }, [loading, items]);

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
    app.toast(on ? tr('{0} adicionado aos favoritos.', ch.name) : tr('{0} removido dos favoritos.', ch.name));
  };

  useBack(() => {
    if (preview) {
      closePreview();
      return true;
    }
    video.stop();
    return false;
  });

  return (
    <>
      <CategorySidebar
        searchLabel={tr('Pesquisar canais')}
        query={query}
        onQuery={(v) => {
          setQuery(v);
          setCursor(0);
        }}
        shortcuts={
          <>
            <SideNavItem focusKey="side-all" icon="live_tv" label={tr('Todos os canais')} selected={sel === 'all' && !query} onPress={() => choose('all')} />
            <SideNavItem icon="star" label={tr('Favoritos')} selected={sel === 'fav' && !query} onPress={() => choose('fav')} />
            <SideNavItem icon="history" label={tr('Recentes')} selected={sel === 'recent' && !query} onPress={() => choose('recent')} />
            <SideNavItem icon="tune" label={tr('Organizar grupos')} selected={false} onPress={() => app.push({ name: 'groups' })} />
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
        <CatalogTopBar tab={0} onRefresh={() => void load(true)} updated={data ? tr('Atualizado às {0}', formatTime(data.at)) : ''} />
        {loading ? (
          <div className="flex-1 flex flex-col items-center justify-center">
            <Spinner />
            <div className="mt-4 text-[15px] text-muted">{tr('A carregar canais…')}</div>
            <ReceivedNote />
          </div>
        ) : error ? (
          <ErrorCard message={error} onRetry={() => void load(true)} />
        ) : (
          <>
            <div className="mt-5 flex items-start">
              <div className="flex-1 min-w-0">
                <div className="text-[26px] font-bold leading-tight ellipsis">{title}</div>
                <div className="mt-1 text-[14px] text-muted">{items.length} canais</div>
              </div>
              <Button variant="tonal" icon="grid_view" label={tr('Guia de TV')} onPress={() => items.length && app.push({ name: 'guide', channels: items, index: safeCursor })} />
            </div>
            <div className="mt-4 flex-1 min-h-0 flex">
              <div className="w-[465px] flex-none h-full">
                {items.length ? (
                  <ChannelList items={items} cursor={safeCursor} setCursor={setCursor} previewId={preview?.id ?? null} onOk={onOk} onFavorite={onFavorite} client={client} />
                ) : (
                  <div className="pt-10 text-center text-[15px] text-muted">
                    {sel === 'fav' ? tr('Ainda não tem favoritos. Carregue no botão vermelho num canal para o marcar.') : tr('Sem canais aqui.')}
                  </div>
                )}
              </div>
              <div className="w-5" />
              <div className="flex-1 min-w-0">
                <Preview channel={preview} list={items} client={client} onFull={() => fullScreen(Math.max(0, items.findIndex((c) => c.id === preview?.id)))} onClose={closePreview} />
              </div>
            </div>
          </>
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
    </>
  );
}

