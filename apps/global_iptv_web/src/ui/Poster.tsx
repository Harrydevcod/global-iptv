import { useEffect, useRef, useState, type ReactNode } from 'react';
import { ratingOf, type VodItem } from '../core/xtream';
import { Button } from './Button';
import { FocusContext, useTv } from './focus';
import { Icon } from './Icon';
import { tr } from '../i18n';

// Capas de filmes/séries (lib/tv/poster_grid.dart) e filas horizontais.

export const POSTER_W = 140;
export const POSTER_H = 210;

export function PosterArt({ item, width = POSTER_W, height = POSTER_H, progress }: { item: Pick<VodItem, 'name' | 'cover' | 'rating'>; width?: number; height?: number; progress?: number }) {
  const [failed, setFailed] = useState(false);
  const rating = ratingOf(item);
  return (
    <div className="relative overflow-hidden rounded-xl" style={{ width, height, background: 'linear-gradient(135deg, #2a1f55, #0d2a3a)' }}>
      {item.cover && !failed ? (
        <img src={item.cover} alt="" loading="lazy" onError={() => setFailed(true)} className="absolute left-0 top-0 w-full h-full" style={{ objectFit: 'cover' }} />
      ) : (
        <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center text-[34px] font-extrabold text-[rgba(255,255,255,0.6)]">
          {item.name.trim().charAt(0).toUpperCase()}
        </div>
      )}
      {rating > 0 && (
        <div className="absolute right-[6px] top-[6px] flex items-center rounded-md px-[6px] py-[1px] text-[12px] font-extrabold" style={{ background: 'rgba(0,0,0,0.6)', color: '#ffb74d' }}>
          <Icon name="star" size={13} className="mr-[2px]" />
          {rating.toFixed(1)}
        </div>
      )}
      <div className="absolute left-0 bottom-0 w-full px-2 pb-2 pt-8" style={{ background: 'linear-gradient(rgba(11,16,32,0), rgba(11,16,32,0.93))' }}>
        <div className="text-[13px] font-bold leading-[16px]" style={{ display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>
          {item.name}
        </div>
        {progress !== undefined && progress > 0 && (
          <div className="mt-[6px] h-[3px] rounded-sm bg-[rgba(255,255,255,0.33)]">
            <div className="h-[3px] rounded-sm bg-accent" style={{ width: `${Math.round(progress * 100)}%` }} />
          </div>
        )}
      </div>
    </div>
  );
}

/** Moldura de foco das capas: cresce, contorno branco e brilho laranja. */
export function focusFrame(focused: boolean): React.CSSProperties {
  return {
    transform: focused ? 'scale(1.06)' : undefined,
    transition: 'transform 120ms',
    borderRadius: 14,
    boxShadow: focused ? '0 0 0 3px #fff, 0 0 16px 1px rgba(255,152,0,0.53)' : undefined,
  };
}

export function PosterCard({ item, progress, onPress, focusKey }: { item: VodItem; progress?: number; onPress(): void; focusKey?: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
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
      <div ref={box} className="pt-3">
        <div className="flex items-center h-10 pl-2">
          {hasFocusedChild && <div className="w-1 h-5 mr-2 rounded-sm bg-accent" />}
          <span className="text-[22px] font-extrabold text-[#dfe4ee]">{title}</span>
          {onMore && (
            <div className="ml-3">
              <Button variant="text" label={tr('Ver tudo ›')} onPress={onMore} />
            </div>
          )}
        </div>
        <div ref={ref} className="flex overflow-hidden px-2 py-3 space-x-[14px]">
          {children}
        </div>
      </div>
    </FocusContext.Provider>
  );
}
