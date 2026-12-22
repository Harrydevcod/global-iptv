import type { ReactNode } from 'react';
import { Icon } from './Icon';

/**
 * Linha de dados (ano, duração, nota…) sem pontos a separar: cada valor é um
 * bloco com espaço à direita. A nota leva a estrela desenhada (não o carácter ★).
 */
export function Meta({ parts, rating, className = '' }: { parts: (ReactNode | false | null | undefined | '')[]; rating?: number; className?: string }) {
  const items = parts.filter((p) => p !== '' && p !== false && p !== null && p !== undefined);
  if (!items.length && !(rating && rating > 0)) return null;
  return (
    <div className={`flex items-center flex-wrap tabular ${className}`}>
      {rating !== undefined && rating > 0 && (
        <span className="mr-5 inline-flex items-center font-semibold text-accent-soft">
          <Icon name="star" size={15} className="mr-1" />
          {rating.toFixed(1)}
        </span>
      )}
      {items.map((p, i) => (
        <span key={i} className="mr-5">
          {p}
        </span>
      ))}
    </div>
  );
}
