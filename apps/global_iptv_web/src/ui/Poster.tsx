import { useEffect, useRef, useState, type ReactNode } from 'react';
import { ratingOf, type VodItem } from '../core/xtream';
import { Button } from './Button';
import { FocusContext, useTv } from './focus';
import { Icon } from './Icon';
import { tr } from '../i18n';
import { LazyImg } from './LazyImg';

// Capas de filmes/séries (lib/tv/poster_grid.dart) e filas horizontais.

export const POSTER_W = 140;
export const POSTER_H = 210;

export function PosterArt({ item, width = POSTER_W, height = POSTER_H, progress, bare }: { item: Pick<VodItem, 'name' | 'cover' | 'rating'>; width?: number; height?: number; progress?: number; bare?: boolean }) {
  const [failed, setFailed] = useState(false);
  const rating = ratingOf(item);
  return (
    <div className="relative overflow-hidden rounded-xl" style={{ width, height, background: 'var(--c-poster)' }}>
      {item.cover && !failed ? (
        <LazyImg src={item.cover} width={width} onError={() => setFailed(true)} className="absolute left-0 top-0 w-full h-full" />
      ) : (
        <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center font-extrabold text-[var(--c-faint)]" style={{ fontSize: Math.round(width * 0.25) }}>
          {item.name.trim().charAt(0).toUpperCase()}
        </div>
      )}
      {rating > 0 && (
        <div className="absolute right-[6px] top-[6px] flex items-center rounded-md px-[6px] py-[1px] text-[13px] font-extrabold" style={{ background: 'var(--c-black-60)', color: 'var(--c-accent-soft)' }}>
          <Icon name="star" size={13} className="mr-[2px]" />
          {rating.toFixed(1)}
        </div>
      )}
      {!bare && <div className="absolute left-0 bottom-0 w-full px-2 pb-2 pt-8" style={{ background: 'linear-gradient(var(--c-bg-deep-00), var(--c-bg-deep-93))' }}>
        <div className="text-[14px] font-bold leading-[17px]" style={{ display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>
          {item.name}
        </div>
        {progress !== undefined && progress > 0 && (
          <div className="mt-[6px] h-[3px] rounded-sm bg-[var(--c-white-33)]">
            <div className="h-[3px] rounded-sm bg-accent" style={{ width: `${Math.round(progress * 100)}%` }} />
          </div>
        )}
      </div>}
    </div>
  );
}

/** Moldura de foco das capas: cresce, contorno branco e brilho laranja. */
export function focusFrame(focused: boolean): React.CSSProperties {
  return {
    transform: focused ? 'scale(1.06)' : undefined,
    transition: 'transform 120ms',
    borderRadius: 14,
    boxShadow: focused ? '0 0 0 3px var(--c-white)' : undefined,
  };
}

export function PosterCard({ item, progress, onPress, focusKey, onFocus }: { item: VodItem; progress?: number; onPress(): void; focusKey?: string; onFocus?: (el?: HTMLElement) => void }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress, onFocus: (layout) => onFocus?.(layout.node as HTMLElement | undefined) });
  return (
    <div ref={ref} onClick={onPress} className="flex-none" style={{ ...focusFrame(focused), width: POSTER_W, height: POSTER_H }}>
      <PosterArt item={item} progress={progress} />
    </div>
  );
}

/** Fila horizontal de capas com título e "Ver tudo ›". */
export function PosterRow({ title, children, onMore, id }: { title: string; children: ReactNode; onMore?: () => void; id: string }) {
  const box = useRef<HTMLDivElement>(null);
  const { ref, focusKey, hasFocusedChild } = useTv<HTMLDivElement>({ focusKey: `row-${id}`, trackChildren: true, saveLastFocusedChild: true, focusable: true, scroll: false });
  // A fila inteira (com o título) fica à vista.
  useEffect(() => {
    if (!hasFocusedChild) return;
    try {
      box.current?.scrollIntoView({ block: 'nearest' });
    } catch {
      // segue
    }
  }, [hasFocusedChild]);
  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={box} data-row="" className="pt-3">
        <div className="flex items-center h-10 pl-2">
          <span className="text-[22px] font-extrabold" style={{ color: hasFocusedChild ? 'var(--c-white)' : 'var(--c-ink-2)', transition: 'color 160ms' }}>{title}</span>
          {onMore && (
            <div className="ml-3">
              <Button variant="text" label={tr('Ver tudo ›')} onPress={onMore} />
            </div>
          )}
        </div>
        {/* Folga para o cartão em foco crescer sem ser cortado nas pontas. */}
        <div ref={ref} className="flex items-start overflow-hidden space-x-[14px]" style={{ padding: '14px 16px', margin: '0 -8px' }}>
          {children}
          <div className="flex-none w-[2px]" />
        </div>
      </div>
    </FocusContext.Provider>
  );
}
