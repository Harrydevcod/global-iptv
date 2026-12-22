import { useEffect, useState } from 'react';
import { useApp, useProgressVersion } from '../app/state';
import type { VodItem } from '../core/xtream';
import { XtreamError } from '../core/xtream';
import { AppBar } from '../ui/AppBar';
import { ErrorCard } from '../ui/CatalogParts';
import { FocusContext, setFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import { PosterArt } from '../ui/Poster';
import { Spinner } from '../ui/Spinner';
import { Meta } from '../ui/Meta';
import { tr } from '../i18n';

// Temporadas e episódios de uma série (episodesView em xtream_screen.dart).

const seasonsCache = new Map<string, Map<string, VodItem[]>>();

function SeasonChip({ label, selected, onPress }: { label: string; selected: boolean; onPress(): void }) {
  const { ref, focused } = useTv<HTMLDivElement>({ onEnterPress: onPress });
  return (
    <div
      ref={ref}
      onClick={onPress}
      className="inline-flex items-center h-8 rounded-lg px-3 mr-2 mb-2 text-[14px] font-medium"
      style={{
        background: selected ? 'var(--c-primary-container)' : 'transparent',
        border: `1px solid ${selected ? 'var(--c-primary-container)' : 'var(--c-outline)'}`,
        boxShadow: focused ? '0 0 0 3px var(--c-white)' : undefined,
      }}
    >
      {selected && <Icon name="check" size={18} className="mr-1" />}
      {label}
    </div>
  );
}

function EpisodeRow({ ep, number, progress, onPress, focusKey }: { ep: VodItem; number: number; progress: number; onPress(): void; focusKey: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div ref={ref} onClick={onPress} className="flex items-center rounded-xl px-4 py-3" style={{ background: focused ? 'var(--c-primary-32)' : 'transparent' }}>
      <div className="flex-none relative">
        {ep.cover ? (
          <img src={ep.cover} alt="" className="rounded-md" style={{ width: 96, height: 54, objectFit: 'cover' }} />
        ) : (
          <div className="w-10 h-10 rounded-full bg-surface-focus flex items-center justify-center text-[15px]">{number}</div>
        )}
        {progress > 0 && (
          <div className="mt-1 h-[3px] rounded-sm bg-[var(--c-white-25)]" style={{ width: ep.cover ? 96 : 40 }}>
            <div className="h-[3px] rounded-sm bg-accent" style={{ width: `${Math.round(progress * 100)}%` }} />
          </div>
        )}
      </div>
      <div className="ml-4 flex-1 min-w-0">
        <div className="text-[16px] ellipsis">{ep.name}</div>
        {ep.plot && (
          <div className="mt-[2px] text-[13px] text-muted" style={{ display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>
            {ep.plot}
          </div>
        )}
      </div>
      <Icon name="play_arrow" size={24} className="ml-3 flex-none" />
    </div>
  );
}

export function Episodes({ series }: { series: VodItem }) {
  const app = useApp();
  useProgressVersion();
  const cacheKey = app.client!.accountKey + series.id;
  const [groups, setGroups] = useState<Map<string, VodItem[]> | null>(seasonsCache.get(cacheKey) ?? null);
  const [error, setError] = useState('');
  const last = app.progress?.lastEpisode(series.id);
  const [season, setSeason] = useState<string | null>(null);
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });

  async function load() {
    setError('');
    try {
      const g = await app.client!.episodes(series.id);
      seasonsCache.set(cacheKey, g);
      setGroups(g);
    } catch (e) {
      setError(e instanceof XtreamError ? e.message : tr('Não foi possível carregar os episódios. Verifique a ligação e tente de novo.'));
    }
  }

  useEffect(() => {
    if (!groups) void load();
  }, []);

  const seasons = groups ? Array.from(groups.keys()).sort((a, b) => Number(a) - Number(b)) : [];
  const lastSeason = last && groups ? seasons.find((s) => groups.get(s)!.some((e) => e.id === last.item.id)) : undefined;
  const current = season ?? lastSeason ?? seasons[0];
  const episodes = (current && groups?.get(current)) || [];
  const ordered = seasons.flatMap((s) => groups!.get(s)!);

  // Foco no episódio onde ficou (ou no primeiro).
  useEffect(() => {
    if (!groups) return;
    const t = setTimeout(() => {
      const target = last && episodes.some((e) => e.id === last.item.id) ? last.item.id : episodes[0]?.id;
      if (target) setFocus(`ep-${target}`);
    }, 0);
    return () => clearTimeout(t);
  }, [!!groups]);

  const playEp = (ep: VodItem) => app.push({ name: 'vod', queue: ordered, index: Math.max(0, ordered.findIndex((e) => e.id === ep.id)), series });

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="w-full h-full flex flex-col">
        <AppBar title={series.name} onBack={app.back} />
        {error ? (
          <ErrorCard message={error} onRetry={() => void load()} />
        ) : !groups ? (
          <div className="flex-1 flex items-center justify-center">
            <Spinner />
          </div>
        ) : (
          <div className="flex-1 min-h-0 flex" style={{ padding: 24 }}>
            <div className="flex-none w-[220px]">
              <PosterArt item={series} width={220} height={330} />
              <div className="mt-3 text-[14px] text-muted">
                <Meta parts={[`${seasons.length} ${seasons.length === 1 ? 'temporada' : 'temporadas'}`, `${ordered.length} episódios`]} />
              </div>
              {last && <div className="mt-2 text-[14px] text-accent-soft">Último visto: {last.item.name}</div>}
            </div>
            <div className="w-8" />
            <div className="flex-1 min-w-0 flex flex-col">
              <div className="flex flex-wrap">
                {seasons.map((s) => (
                  <SeasonChip key={s} label={Number(s) === 0 ? tr('Especiais') : tr('Temporada {0}', s)} selected={s === current} onPress={() => setSeason(s)} />
                ))}
              </div>
              <div className="mt-2 flex-1 min-h-0 overflow-y-auto">
                {episodes.map((ep, i) => (
                  <EpisodeRow key={ep.id} focusKey={`ep-${ep.id}`} ep={ep} number={ep.episode || i + 1} progress={app.progress?.episodeFraction(ep) ?? 0} onPress={() => playEp(ep)} />
                ))}
              </div>
            </div>
          </div>
        )}
      </div>
    </FocusContext.Provider>
  );
}
