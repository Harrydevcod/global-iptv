import { ReceivedNote } from './ReceivedNote';
import { POSTER_H, POSTER_W } from './Poster';

// Espera com a forma do conteúdo (em vez da roda): blocos lisos e uma frase.
// Sem brilho a correr: só opacidade, que é barata nas TVs de 2020.

const block = { background: 'var(--c-surface)' } as const;

function Caption({ text }: { text: string }) {
  return (
    <div className="pt-2">
      <div className="text-[15px] text-muted">{text}</div>
      <ReceivedNote />
    </div>
  );
}

/** Lista de canais a chegar: logótipo, nome e programa. */
export function SkeletonList({ rows = 7, text }: { rows?: number; text: string }) {
  return (
    <div className="flex-1 min-h-0 overflow-hidden pt-2" aria-busy="true">
      <Caption text={text} />
      <div className="animate-pulse motion-reduce:animate-none">
        {Array.from({ length: rows }, (_, i) => (
          <div key={i} className="flex items-center h-14 mt-2 px-4 rounded-xl" style={{ background: 'var(--c-white-05)' }}>
            <div className="flex-none w-[34px] h-[34px] rounded-lg" style={block} />
            <div className="ml-4 flex-1">
              <div className="h-[12px] rounded" style={{ ...block, width: `${38 + ((i * 17) % 30)}%` }} />
              <div className="mt-2 h-[10px] rounded" style={{ ...block, width: `${24 + ((i * 11) % 24)}%`, opacity: 0.7 }} />
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}

/** Mosaico de capas a chegar. */
export function SkeletonPosters({ count = 12, text }: { count?: number; text: string }) {
  return (
    <div className="flex-1 min-h-0 overflow-hidden pt-2" aria-busy="true">
      <Caption text={text} />
      <div className="flex flex-wrap animate-pulse motion-reduce:animate-none" style={{ margin: '8px -7px 0' }}>
        {Array.from({ length: count }, (_, i) => (
          <div key={i} className="rounded-xl" style={{ ...block, width: POSTER_W, height: POSTER_H, margin: 7 }} />
        ))}
      </div>
    </div>
  );
}

