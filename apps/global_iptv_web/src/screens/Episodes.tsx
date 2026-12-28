import { useEffect, useState } from 'react';
import { SkeletonList } from '../ui/Skeleton';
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
import { lang, tr } from '../i18n';
import { useBack } from '../app/back';
import { cachedRecap, fetchRecap, hasAiKey, type RecapRequest } from '../core/recap';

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
          {progress >= 0.95 && <span className="ml-3 flex-none text-[13px] font-semibold text-[var(--c-ok)]">{tr('Visto')}</span>}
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

  // Resumo com IA até ao último episódio visto (sem contar o que vem depois).
  const [recap, setRecap] = useState<{ text: string; busy: boolean } | null>(null);
  const recapReq: RecapRequest | null = (() => {
    if (!last || !groups) return null;
    const i = ordered.findIndex((e) => e.id === last.item.id);
    if (i < 0) return null;
    const s = seasons.find((x) => groups.get(x)!.includes(ordered[i])) ?? '';
    const n = ordered[i].episode || (groups.get(s) ?? []).indexOf(ordered[i]) + 1;
    return { series, watched: ordered.slice(0, i + 1), upTo: tr('T{0} E{1}', s, n), language: lang() === 'en' ? 'English' : 'português de Portugal' };
  })();
  async function openRecap() {
    if (!recapReq) return;
    if (!hasAiKey() && !cachedRecap(recapReq)) {
      setRecap({ text: tr('Para o resumo é preciso uma chave de IA (Gemini ou Groq, grátis). Ponha-a em Definições > Legendas online.'), busy: false });
      return;
    }
    setRecap({ text: '', busy: true });
    try {
      setRecap({ text: await fetchRecap(recapReq), busy: false });
    } catch (e) {
      setRecap({ text: tr('Não foi possível fazer o resumo ({0}).', e instanceof Error ? e.message : '?'), busy: false });
    }
  }
  useEffect(() => {
    if (recap) setTimeout(() => setFocus('recap-close'), 0);
  }, [!!recap]);
  useBack(() => {
    if (!recap) return false;
    setRecap(null);
    setFocus('ep-resume');
    return true;
  }, !!recap);

  const playEp = (ep: VodItem) => app.push({ name: 'vod', queue: ordered, index: Math.max(0, ordered.findIndex((e) => e.id === ep.id)), series });

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="w-full h-full flex flex-col">
        <AppBar title={series.name} onBack={app.back} />
        {error ? (
          <ErrorCard message={error} onRetry={() => void load()} />
        ) : !groups ? (
          <div className="flex-1 min-h-0 flex" style={{ padding: 24 }}>
            <div className="flex-none w-[220px]">
              <PosterArt item={series} width={220} height={330} />
            </div>
            <div className="ml-8 flex-1 min-w-0 flex flex-col">
              <SkeletonList rows={6} text={tr('A carregar episódios…')} />
            </div>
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
                  {recapReq && (
                    <div className="mt-3">
                      <Button focusKey="ep-recap" full variant="outlined" icon="auto_awesome" label={tr('Resumo até aqui')} onPress={() => void openRecap()} />
                    </div>
                  )}
                </div>
              )}
            </div>
            <div className="w-8" />
            <div className="flex-1 min-w-0 flex flex-col relative">
              {recap && recapReq && (
                <div className="absolute left-0 top-0 w-full h-full rounded-[14px] bg-surface p-6 flex flex-col" style={{ zIndex: 5, border: '1px solid var(--c-white-13)' }}>
                  <div className="flex items-center text-[13px] font-semibold text-muted">
                    <Icon name="auto_awesome" size={18} />
                    <span className="ml-2">{tr('Resumo com IA até {0} · sem surpresas do que vem a seguir', recapReq.upTo)}</span>
                  </div>
                  <div className="mt-2 text-[22px] font-bold">{series.name}</div>
                  <div className="mt-4 flex-1 min-h-0 overflow-y-auto text-[17px] leading-relaxed" style={{ whiteSpace: 'pre-line' }}>
                    {recap.busy ? <Spinner /> : recap.text}
                  </div>
                  <div className="mt-4 flex">
                    <Button focusKey="recap-close" icon="play_arrow" label={resume?.label ?? tr('Fechar')} onPress={() => (resume ? playEp(resume.ep) : setRecap(null))} />
                    <div className="w-3" />
                    <Button variant="outlined" label={tr('Fechar')} onPress={() => { setRecap(null); setFocus('ep-resume'); }} />
                  </div>
                </div>
              )}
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
