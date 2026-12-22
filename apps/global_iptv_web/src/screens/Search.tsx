import { toChannel } from './Home';
import { useEffect, useMemo, useRef, useState } from 'react';
import { filterAllowed, useApp } from '../app/state';
import { loadLive } from '../core/liveCache';
import { normalizeForSearch, searchByName } from '../core/search';
import { loadVod } from '../core/vodCache';
import type { Channel, VodItem } from '../core/xtream';
import { AppBar } from '../ui/AppBar';
import { ChannelLogo } from '../ui/ChannelLogo';
import { FocusContext, setFocus, useInitialFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import type { IconName } from '../ui/icons';
import { Spinner } from '../ui/Spinner';
import { TextField } from '../ui/TextField';
import { tr } from '../i18n';

// Pesquisa única: canais, filmes e séries de uma vez (lib/tv/search_screen.dart).

type Kind = 'live' | 'movie' | 'series';
const labels: Record<Kind, string> = { live: 'Canais', movie: 'Filmes', series: 'Séries' };
const icons: Record<Kind, IconName> = { live: 'live_tv', movie: 'movie', series: 'video_library' };

function ResultRow({ title, logo, icon, onPress, focusKey }: { title: string; logo: string; icon: IconName; onPress(): void; focusKey?: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div ref={ref} onClick={onPress} className="flex items-center h-14 rounded-xl px-4" style={{ background: focused ? 'var(--c-primary-32)' : 'transparent' }}>
      <ChannelLogo url={logo} size={36} fallback={icon} name={icon === 'live_tv' ? title : undefined} />
      <span className="ml-4 text-[16px] ellipsis">{title}</span>
    </div>
  );
}

export function Search() {
  const app = useApp();
  const client = app.client!;
  const [channels, setChannels] = useState<Channel[] | null>(null);
  const [movies, setMovies] = useState<VodItem[] | null>(null);
  const [series, setSeries] = useState<VodItem[] | null>(null);
  const [failed, setFailed] = useState<Kind[]>([]);
  const [text, setText] = useState('');
  const [query, setQuery] = useState('');
  const timer = useRef<ReturnType<typeof setTimeout>>();
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });
  useInitialFocus('search-field');
  const recents = (app.library?.recents ?? []).slice(0, 8);

  useEffect(() => {
    const fail = (k: Kind) => () => setFailed((f) => [...f, k]);
    loadLive(client).then((d) => setChannels(filterAllowed(app, d.channels, d.categories).items), fail('live'));
    loadVod(client, 'movie').then((d) => setMovies(filterAllowed(app, d.items, d.categories).items), fail('movie'));
    loadVod(client, 'series').then((d) => setSeries(filterAllowed(app, d.items, d.categories).items), fail('series'));
    return () => clearTimeout(timer.current);
  }, []);

  const onText = (v: string) => {
    setText(v);
    clearTimeout(timer.current);
    timer.current = setTimeout(() => setQuery(v), 300);
  };

  const searching = normalizeForSearch(query).length > 0;
  const results = useMemo(
    () => ({
      live: searching && channels ? searchByName(channels, query, 60) : [],
      movie: searching && movies ? searchByName(movies, query, 60) : [],
      series: searching && series ? searchByName(series, query, 60) : [],
    }),
    [query, channels, movies, series],
  );
  const loaded: Record<Kind, boolean> = { live: !!channels, movie: !!movies, series: !!series };
  const status = (['live', 'movie', 'series'] as Kind[]).every((k) => loaded[k] || failed.includes(k))
    ? ''
    : (['live', 'movie', 'series'] as Kind[]).map((k) => (loaded[k] ? `${tr(labels[k])} ✓` : failed.includes(k) ? tr('{0} indisponível', tr(labels[k])) : tr('{0} a carregar…', tr(labels[k])))).join(' · ');
  const order = (['live', 'movie', 'series'] as Kind[]).filter((k) => results[k].length);
  const total = order.reduce((n, k) => n + results[k].length, 0);

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="w-full h-full flex flex-col">
        <AppBar title={tr('Pesquisar')} onBack={app.back} />
        <div className="flex-1 min-h-0 flex flex-col" style={{ padding: 24 }}>
          <TextField
            focusKey="search-field"
            icon="search"
            label={tr('Canal, filme ou série')}
            value={text}
            onChange={onText}
            onSubmit={() => {
              clearTimeout(timer.current);
              setQuery(text);
              setTimeout(() => setFocus('search-first'), 50);
            }}
          />
          {status && (
            <div className="mt-2 flex items-center text-[14px] text-muted">
              <Spinner size={14} />
              <span className="ml-2">{status}</span>
            </div>
          )}
          <div className="mt-3 flex-1 min-h-0 overflow-y-auto">
            {!searching ? (
              <>
                <div className="px-4 pt-4 text-[15px] text-muted">{tr('Escreva o nome de um canal, filme ou série. Os resultados aparecem enquanto escreve.')}</div>
                {recents.length > 0 && (
                  <>
                    <div className="flex items-center px-4 pt-6 pb-1 text-[15px] font-semibold text-muted">
                      <Icon name="history" size={18} className="mr-2" />
                      {tr('Vistos recentemente')}
                    </div>
                    {recents.map((r, i) => (
                      <ResultRow key={r.id} title={r.name} logo={r.logo} icon="live_tv" onPress={() => app.push({ name: 'player', channels: recents.map(toChannel), index: i })} />
                    ))}
                  </>
                )}
              </>
            ) : !total && !status ? (
              <div className="pt-10 text-center text-[15px] text-muted">{tr('Nada encontrado para “{0}”.', query.trim())}</div>
            ) : (
              order.map((k, ki) => (
                <div key={k}>
                  <div className="flex items-center px-4 pt-4 pb-1 text-[15px] font-semibold text-muted">
                    <Icon name={icons[k]} size={18} className="mr-2" />
                    {tr(labels[k])} ({results[k].length})
                  </div>
                  {k === 'live'
                    ? results.live.map((c, i) => (
                        <ResultRow
                          key={c.id}
                          focusKey={ki === 0 && i === 0 ? 'search-first' : undefined}
                          title={c.name}
                          logo={c.logo}
                          icon="live_tv"
                          onPress={() => app.push({ name: 'player', channels: results.live, index: i })}
                        />
                      ))
                    : results[k].map((it, i) => (
                        <ResultRow
                          key={it.id}
                          focusKey={ki === 0 && i === 0 ? 'search-first' : undefined}
                          title={it.name}
                          logo={it.cover}
                          icon={icons[k]}
                          onPress={() => app.push({ name: 'details', item: it })}
                        />
                      ))}
                </div>
              ))
            )}
          </div>
        </div>
      </div>
    </FocusContext.Provider>
  );
}
