import { useEffect, useMemo, useState } from 'react';
import { sizedImage } from '../core/imageSize';
import { localizeInfo } from '../core/contentLang';
import { useApp, useLibraryVersion, useProgressVersion } from '../app/state';
import { loadInfo, peekVod } from '../core/vodCache';
import { ratingOf, type VodInfo, type VodItem } from '../core/xtream';
import { Button, IconButton } from '../ui/Button';
import { FocusContext, useInitialFocus, useTv } from '../ui/focus';
import { PosterArt, PosterCard, PosterRow } from '../ui/Poster';
import { Meta } from '../ui/Meta';
import { usePlayItem } from './VodBrowse';
import { tr } from '../i18n';

// Página do filme/série (lib/tv/movie_details.dart): imagem larga, cartaz,
// sinopse, elenco, "Ver"/"Continuar", "Desde o início" e títulos parecidos.

export function Details({ item }: { item: VodItem }) {
  const app = useApp();
  useProgressVersion();
  useLibraryVersion();
  const play = usePlayItem();
  const [info, setInfo] = useState<VodInfo | null>(null);
  const [loading, setLoading] = useState(true);
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });
  useInitialFocus('details-play');

  useEffect(() => {
    let alive = true;
    loadInfo(app.client!, item)
      .then((i) => {
        if (!alive) return;
        setInfo(i);
        // Título, descrição e géneros na língua de Definições (TMDB ou IA), quando houver chave.
        void localizeInfo(item, i).then((l) => alive && l !== i && setInfo(l));
      })
      .catch(() => undefined)
      .finally(() => alive && setLoading(false));
    return () => {
      alive = false;
    };
  }, []);

  const series = item.kind === 'series';
  const done = app.progress?.fraction(item) ?? 0;
  const last = series ? app.progress?.lastEpisode(item.id) : undefined;
  const started = series ? !!last : done > 0 && done < 0.95;
  const similar = useMemo(() => {
    const all = peekVod(app.client!, item.kind)?.items ?? [];
    return all.filter((i) => i.categoryId === item.categoryId && i.id !== item.id).slice(0, 20);
  }, []);

  // Fundo só com imagem larga; a capa ao alto já aparece à esquerda.
  const backdrop = info?.backdrop || '';
  const meta = <Meta parts={[info?.year || (item.year ? String(item.year) : ''), info?.duration ?? '']} rating={ratingOf(item)} />;
  const fact = (label: string, value?: string) =>
    value ? (
      <div className="mt-[6px] text-[15px]" style={{ display: '-webkit-box', WebkitLineClamp: 3, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>
        <span className="text-[var(--c-dim)]">{label}: </span>
        {value}
      </div>
    ) : null;

  const onPlay = () => {
    if (series && last) {
      app.push({ name: 'episodes', series: item });
      return;
    }
    play(item);
  };

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="relative w-full h-full overflow-hidden" style={{ background: 'var(--c-bg-deep)' }}>
        {backdrop && (
          <div className="absolute right-0 top-0 h-[460px]" style={{ width: '72%' }}>
            <img src={sizedImage(backdrop, 1280)} alt="" className="w-full h-full" style={{ objectFit: 'cover', objectPosition: 'top center', opacity: 0.85 }} />
          </div>
        )}
        {/* Véus só para ler o texto por cima da imagem. */}
        <div className="absolute left-0 top-0 w-full h-full" style={{ background: 'linear-gradient(90deg, var(--c-bg-deep) 0%, var(--c-bg-deep-95) 30%, var(--c-bg-deep-60) 60%, var(--c-bg-deep-00) 100%)' }} />
        <div className="absolute left-0 top-0 w-full h-full" style={{ background: 'linear-gradient(0deg, var(--c-bg-deep) 0%, var(--c-bg-deep) 36%, var(--c-bg-deep-00) 64%)' }} />
        <div className="absolute left-0 top-0 w-full h-full overflow-y-auto">
          <div className="h-14 flex items-center px-1">
            <IconButton icon="arrow_back" onPress={app.back} />
          </div>
          <div className="flex items-start" style={{ padding: '20px 48px 32px 48px' }}>
            <div className="flex-none">
              <PosterArt bare item={{ ...item, rating: '', name: info?.title || item.name, cover: info?.poster || item.cover }} width={220} height={330} />
            </div>
            <div className="ml-10 flex-1 min-w-0 max-w-[720px]">
              <div className="text-[40px] font-extrabold leading-[1.1] tracking-[-0.5px]">{info?.title || item.name}</div>
              <div className="mt-3 text-[16px] text-[var(--c-ink-2)]">{meta}</div>
              {!series && started && (
                <div className="mt-3 h-1 w-[280px] rounded-sm bg-[var(--c-white-20)]">
                  <div className="h-1 rounded-sm bg-primary-fill" style={{ width: `${Math.round(done * 100)}%` }} />
                </div>
              )}
              {series && last && <div className="mt-3 text-[14px] text-accent-soft">Último visto: {last.item.name}</div>}
              <div className="mt-[18px] flex">
                <Button focusKey="details-play" icon="play_arrow" label={series ? (last ? tr('Continuar') : tr('Episódios')) : started ? tr('Continuar') : tr('Ver')} onPress={onPlay} />
                {!series && started && (
                  <>
                    <div className="w-3" />
                    <Button
                      variant="outlined"
                      icon="replay"
                      label={tr('Desde o início')}
                      onPress={() => {
                        app.progress?.forget(item);
                        play(item);
                      }}
                    />
                  </>
                )}
                {series && last && (
                  <>
                    <div className="w-3" />
                    <Button variant="outlined" icon="video_library" label={tr('Todos os episódios')} onPress={() => app.push({ name: 'episodes', series: item })} />
                  </>
                )}
                {app.library && (
                  <>
                    <div className="w-3" />
                    <Button
                      variant="outlined"
                      icon={app.library.inMyList(item) ? 'check' : 'add'}
                      label={app.library.inMyList(item) ? tr('Na minha lista') : tr('A minha lista')}
                      onPress={() => {
                        const on = app.library!.toggleMyList(item);
                        app.toast(on ? tr('Guardado em A minha lista.') : tr('Tirado de A minha lista.'));
                      }}
                    />
                  </>
                )}
              </div>
              <div className="mt-5 max-w-[760px]">
                {loading ? (
                  <div className="h-1 w-[240px] rounded-sm bg-[var(--c-primary-30)] overflow-hidden">
                    <div className="h-1 w-1/3 bg-primary-fill animate-pulse motion-reduce:animate-none" />
                  </div>
                ) : (
                  info?.plot && <div className="text-[17px] leading-[1.5] text-[var(--c-ink)]" style={{ display: '-webkit-box', WebkitLineClamp: 5, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>{info.plot}</div>
                )}
                {fact(tr('Género'), info?.genre)}
                {fact(tr('Elenco'), info?.cast)}
                {fact(tr('Realização'), info?.director)}
              </div>
            </div>
          </div>
          {similar.length > 0 && (
            <div className="px-10 pb-8">
              <PosterRow id="similar" title={series ? tr('Séries parecidas') : tr('Filmes parecidos')}>
                {similar.map((it) => (
                  <PosterCard key={it.id} item={it} progress={app.progress?.fraction(it)} onPress={() => app.replace({ name: 'details', item: it })} />
                ))}
              </PosterRow>
            </div>
          )}
        </div>
      </div>
    </FocusContext.Provider>
  );
}
