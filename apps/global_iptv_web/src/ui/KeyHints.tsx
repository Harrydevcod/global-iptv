import { Icon } from './Icon';
import type { IconName } from './icons';

// Ajuda das teclas do comando, com as teclas desenhadas (em vez de ▲▼◀▶ e pontos).
export type KeyCap = IconName | { text: string };

function Cap({ k }: { k: KeyCap }) {
  return (
    <span className="inline-flex items-center justify-center h-[26px] min-w-[26px] px-[6px] mr-[4px] rounded-[6px] text-[13px] font-bold text-ink" style={{ background: 'var(--c-white-13)' }}>
      {typeof k === 'string' ? <Icon name={k} size={18} /> : k.text}
    </span>
  );
}

export function KeyHints({ items, className = '' }: { items: [KeyCap[], string][]; className?: string }) {
  return (
    <div className={`flex items-center flex-wrap text-[14px] text-[var(--c-dim)] ${className}`}>
      {items.map(([keys, label], i) => (
        <span key={i} className="inline-flex items-center mr-4 mt-1">
          {keys.map((k, j) => (
            <Cap key={j} k={k} />
          ))}
          <span className="ml-[4px]">{label}</span>
        </span>
      ))}
    </div>
  );
}
