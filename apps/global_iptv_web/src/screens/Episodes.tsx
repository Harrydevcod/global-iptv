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
import { Button } from '../ui/Button';
import { episodeTitle } from '../core/episodeTitle';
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

function EpisodeRow({ ep, title, number, progress, onPress, focusKey }: { ep: VodItem; title: string; number: number; progress: number; onPress(): void; focusKey: string }) {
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
        <div className="flex items-center">
          <span className="flex-none mr-2 text-[14px] text-[var(--c-dim)] tabular">{number}.</span>
          <span className="text-[16px] ellipsis">{title}</span>
          {progress >= 0.95 && <span className="ml-3 flex-none text-[12px] font-semibold text-[var(--c-ok)]">{tr('Visto')}</span>}
        </div>
        {ep.plot && (
          <div className="mt-[2px] text-[13px] text-muted" style={{ display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>
            {ep.plot}
          </div>
        )}
      </div>
      <Icon name={progress >= 0.95 ? 'check' : 'play_arrow'} size={24} className="ml-3 flex-none" style={progress >= 0.95 ? { color: 'var(--c-ok)' } : undefined} />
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
      if (ordered.length) setFocus('ep-resume');
    }, 0);
    return () => clearTimeout(t);
  }, [!!groups]);

  // Botão principal: continuar o episódio a meio, ou o seguinte ao último visto.
  const resume = (() => {
    if (!ordered.length) return null;
    const num = (e: VodItem) => e.episode || (groups?.get(seasonOf(e)) ?? []).indexOf(e) + 1;
    const seasonOf = (e: VodItem) => seasons.find((s) => groups!.get(s)!.includes(e)) ?? '';
    const label = (e: VodItem) => tr('T{0} E{1}', seasonOf(e), num(e));
    if (last) {
      const i = ordered.findIndex((e) => e.id === last.item.id);
      const f = i >= 0 ? app.progress?.episodeFraction(ordered[i]) ?? 0 : 0;
      if (i >= 0 && f < 0.95) return { ep: ordered[i], label: tr('Continuar {0}', label(ordered[i])), hint: episodeTitle(ordered[i].name, series.name, num(ordered[i])) };
      if (i >= 0 && i + 1 < ordered.length) return { ep: ordered[i + 1], label: tr('Ver {0}', label(ordered[i + 1])), hint: tr('A seguir ao último que viu') };
    }
    return { ep: ordered[0], label: tr('Ver {0}', label(ordered[0])), hint: tr('Desde o início') };
  })();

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
                <Meta parts={[seasons.length === 1 ? tr('1 temporada') : tr('{0} temporadas', seasons.length), tr('{0} episódios', ordered.length)]} />
              </div>
              {resume && (
                <div className="mt-4">
                  <Button focusKey="ep-resume" full icon="play_arrow" label={resume.label} onPress={() => playEp(resume.ep)} />
                  <div className="mt-2 text-[13px] text-muted ellipsis">{resume.hint}</div>
                </div>
              )}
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
                  <EpisodeRow key={ep.id} focusKey={`ep-${ep.id}`} ep={ep} title={episodeTitle(ep.name, series.name, ep.episode || i + 1)} number={ep.episode || i + 1} progress={app.progress?.episodeFraction(ep) ?? 0} onPress={() => playEp(ep)} />
                ))}
              </div>
            </div>
          </div>
        )}
      </div>
    </FocusContext.Provider>
  );
}
