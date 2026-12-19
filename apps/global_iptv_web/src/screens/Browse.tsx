import { useEffect, useRef, useState } from 'react';
import type { Category, Channel, XtreamClient } from '../core/xtream';
import { XtreamError } from '../core/xtream';
import { exitApp } from '../platform/platform';
import { clamp, useKeys } from '../keys';
import { Logo } from './Logo';

export const ALL = '__all__';
export const SETTINGS = '__settings__';

interface Props {
  client: XtreamClient;
  active: boolean;
  initialCategory?: string;
  initialChannel?: string;
  onPlay(channels: Channel[], index: number, categoryId: string): void;
  onSettings(): void;
}

const ROW = 76;
const VISIBLE = 11;

/** Lista com só as linhas visíveis no DOM (milhares de canais sem pesar à TV). */
function Window<T>({ items, selected, focused, render }: { items: T[]; selected: number; focused: boolean; render(item: T, i: number, sel: boolean): JSX.Element }) {
  const start = clamp(selected - Math.floor(VISIBLE / 2), 0, Math.max(0, items.length - VISIBLE));
  const slice = items.slice(start, start + VISIBLE);
  return (
    <div className="relative" style={{ height: ROW * VISIBLE }}>
      {slice.map((item, k) => {
        const i = start + k;
        return (
          <div key={i} className="absolute left-0 right-0" style={{ top: k * ROW, height: ROW - 8 }}>
            {render(item, i, focused && i === selected)}
          </div>
        );
      })}
    </div>
  );
}

export function Browse({ client, active, initialCategory, initialChannel, onPlay, onSettings }: Props) {
  const [categories, setCategories] = useState<Category[] | null>(null);
  const [catIndex, setCatIndex] = useState(0);
  const [channels, setChannels] = useState<Channel[] | null>(null);
  const [chIndex, setChIndex] = useState(0);
  const [column, setColumn] = useState<0 | 1>(0);
  const [error, setError] = useState('');
  const [loadMs, setLoadMs] = useState<number | null>(null);
  const cache = useRef(new Map<string, Channel[]>());
  const restored = useRef(false);

  const cats: Category[] = [{ id: SETTINGS, name: 'Opções e teste' }, { id: ALL, name: 'Todos os canais' }, ...(categories ?? [])];
  const cat = cats[clamp(catIndex, 0, cats.length - 1)];

  useEffect(() => {
    client
      .liveCategories()
      .then((list) => {
        setCategories(list);
        const all: Category[] = [{ id: SETTINGS, name: '' }, { id: ALL, name: '' }, ...list];
        const i = all.findIndex((c) => c.id === initialCategory);
        setCatIndex(i > 0 ? i : list.length ? 2 : 1);
      })
      .catch((e) => setError(e instanceof XtreamError ? e.message : 'Falha ao carregar as categorias.'));
  }, [client]);

  useEffect(() => {
    if (!categories || cat.id === SETTINGS) return;
    const hit = cache.current.get(cat.id);
    if (hit) {
      setChannels(hit);
      return;
    }
    setChannels(null);
    let alive = true;
    const t0 = performance.now();
    const timer = setTimeout(() => {
      client
        .liveStreams(cat.id === ALL ? undefined : cat.id)
        .then((list) => {
          cache.current.set(cat.id, list);
          if (!alive) return;
          setLoadMs(Math.round(performance.now() - t0));
          setChannels(list);
          if (!restored.current && initialChannel) {
            restored.current = true;
            const i = list.findIndex((c) => c.id === initialChannel);
            if (i >= 0) {
              setChIndex(i);
              setColumn(1);
              return;
            }
          }
          setChIndex(0);
        })
        .catch((e) => alive && setError(e instanceof XtreamError ? e.message : 'Falha ao carregar os canais.'));
    }, 250); // espera o utilizador parar de percorrer categorias
    return () => {
      alive = false;
      clearTimeout(timer);
    };
  }, [categories, cat.id]);

  useKeys(
    (key) => {
      if (key === 'back') {
        if (column === 1) return setColumn(0);
        return exitApp();
      }
      if (column === 0) {
        if (key === 'up') return setCatIndex((i) => clamp(i - 1, 0, cats.length - 1));
        if (key === 'down') return setCatIndex((i) => clamp(i + 1, 0, cats.length - 1));
        if (key === 'ok' || key === 'right') {
          if (cat.id === SETTINGS) return key === 'ok' ? onSettings() : undefined;
          if (channels && channels.length) setColumn(1);
          return;
        }
        if (key === 'red') return onSettings();
        return false;
      }
      const list = channels ?? [];
      if (key === 'left') return setColumn(0);
      if (key === 'up') return setChIndex((i) => clamp(i - 1, 0, list.length - 1));
      if (key === 'down') return setChIndex((i) => clamp(i + 1, 0, list.length - 1));
      if (key === 'chUp') return setChIndex((i) => clamp(i - VISIBLE, 0, list.length - 1));
      if (key === 'chDown') return setChIndex((i) => clamp(i + VISIBLE, 0, list.length - 1));
      if (key === 'ok' && list[chIndex]) return onPlay(list, chIndex, cat.id);
      if (key === 'red') return onSettings();
      return false;
    },
    active,
  );

  return (
    <div className="w-full h-full flex bg-ink-950">
      <aside className="w-[560px] h-full bg-ink-900 border-r border-ink-700 px-8 pt-12">
        <div className="mb-10 px-4">
          <Logo small />
        </div>
        {!categories && !error && <p className="px-4 text-2xl text-slate-400">A carregar categorias…</p>}
        <Window
          items={cats}
          selected={catIndex}
          focused={column === 0}
          render={(c, i, sel) => (
            <div
              className={`h-full flex items-center rounded-xl px-6 text-[28px] ${sel ? 'focus-ring bg-ink-700 text-white' : i === catIndex ? 'bg-ink-800 text-white' : 'text-slate-300'} ${c.id === SETTINGS ? 'text-accent-400' : ''}`}
            >
              <span className="ellipsis">{c.name}</span>
            </div>
          )}
        />
      </aside>
      <main className="flex-1 h-full px-12 pt-12">
        <div className="flex items-baseline justify-between mb-8">
          <h1 className="text-4xl font-bold ellipsis">{cat.id === SETTINGS ? 'Opções e teste' : cat.name}</h1>
          <span className="text-2xl text-slate-400">
            {channels && cat.id !== SETTINGS ? `${channels.length} canais` : ''}
            {loadMs !== null && cat.id !== SETTINGS ? ` · ${loadMs} ms` : ''}
          </span>
        </div>
        {error && <p className="text-3xl text-red-400">{error}</p>}
        {cat.id === SETTINGS ? (
          <p className="text-3xl text-slate-300 leading-relaxed">
            Prima <b className="text-accent">OK</b> para abrir: formato do vídeo (TS ou HLS), motor do leitor (AVPlay ou HTML5), dados desta TV e terminar sessão.
          </p>
        ) : !channels ? (
          !error && <p className="text-3xl text-slate-400">A carregar canais…</p>
        ) : channels.length === 0 ? (
          <p className="text-3xl text-slate-400">Esta categoria não tem canais.</p>
        ) : (
          <Window
            items={channels}
            selected={chIndex}
            focused={column === 1}
            render={(c, i, sel) => (
              <div className={`h-full flex items-center rounded-xl px-6 ${sel ? 'focus-ring bg-ink-700' : i % 2 ? 'bg-ink-900' : ''}`}>
                <span className="w-24 text-2xl text-slate-500">{c.num || i + 1}</span>
                <span className="w-20 h-14 mr-6 flex items-center justify-center">
                  {c.logo && <img src={c.logo} alt="" loading="lazy" className="max-w-full max-h-full" onError={(e) => (e.currentTarget.style.display = 'none')} />}
                </span>
                <span className="flex-1 text-[30px] text-white ellipsis">{c.name}</span>
                {c.catchup && <span className="ml-4 text-xl text-accent">↺</span>}
              </div>
            )}
          />
        )}
        <p className="absolute bottom-8 text-xl text-slate-500">Setas para navegar · OK abre · CH± salta página · Vermelho: opções · Voltar sai</p>
      </main>
    </div>
  );
}
