import { Icon } from './Icon';
import type { IconName } from './icons';

// Ajuda das teclas do comando, com as teclas desenhadas (em vez de ▲▼◀▶ e pontos).
export type KeyCap = IconName | { text: string };

function Cap({ k }: { k: KeyCap }) {
  return (
    <span className="inline-flex items-center justify-center h-[22px] min-w-[22px] px-[5px] mr-[3px] rounded-[5px] text-[11px] font-bold text-ink" style={{ background: 'var(--c-white-13)' }}>
      {typeof k === 'string' ? <Icon name={k} size={16} /> : k.text}
    </span>
  );
}

export function KeyHints({ items, className = '' }: { items: [KeyCap[], string][]; className?: string }) {
  return (
    <div className={`flex items-center flex-wrap text-[12px] text-[var(--c-dim)] ${className}`}>
      {items.map(([keys, label], i) => (
        <span key={i} className="inline-flex items-center mr-4 mt-1">
          {keys.map((k, j) => (
            <Cap key={j} k={k} />
          ))}
          <span className="ml-[3px]">{label}</span>
        </span>
      ))}
    </div>
  );
}
