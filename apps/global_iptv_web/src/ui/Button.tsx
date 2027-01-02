import type { ReactNode } from 'react';
import { Icon } from './Icon';
import type { IconName } from './icons';
import { useTv } from './focus';

type Variant = 'filled' | 'outlined' | 'text' | 'tonal';

interface Props {
  label: ReactNode;
  icon?: IconName;
  variant?: Variant;
  onPress?: () => void;
  focusKey?: string;
  className?: string;
  full?: boolean;
  disabled?: boolean;
}

const styles: Record<Variant, string> = {
  filled: 'bg-primary-fill text-[var(--c-on-primary)]',
  outlined: 'text-ink border border-[var(--c-field)]',
  text: 'text-primary',
  tonal: 'bg-primary-container text-white',
};

/** Botões de 40 px, cantos de 10 px, foco branco de 3 px. O principal acende a laranja com o foco (assinatura da marca). */
export function Button({ label, icon, variant = 'filled', onPress, focusKey, className = '', full, disabled }: Props) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: () => !disabled && onPress?.(), focusable: !disabled });
  return (
    <div
      ref={ref}
      onClick={() => !disabled && onPress?.()}
      className={`relative inline-flex items-center justify-center h-10 rounded-[10px] text-[15px] font-semibold select-none whitespace-nowrap ${
        icon ? 'pl-4 pr-6' : 'px-6'
      } ${focused && variant === 'filled' ? 'bg-accent text-[var(--c-on-accent)]' : styles[variant]} ${focused && variant === 'text' ? 'bg-[var(--c-primary-35)]' : ''} ${full ? 'w-full' : ''} ${
        disabled ? 'opacity-40' : ''
      } ${className}`}
      style={focused ? { boxShadow: '0 0 0 3px var(--c-white)', borderColor: 'transparent' } : undefined}
    >
      {icon && <Icon name={icon} size={18} className="mr-2" />}
      {label}
    </div>
  );
}

export function IconButton({ icon, onPress, focusKey, active, color, title }: { icon: IconName; onPress?: () => void; focusKey?: string; active?: boolean; color?: string; title?: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div
      ref={ref}
      title={title}
      onClick={onPress}
      className={`w-10 h-10 rounded-full flex items-center justify-center ${focused ? 'bg-[var(--c-primary-35)]' : ''} ${active ? 'bg-[var(--c-accent-15)]' : ''}`}
      style={{ color: color ?? 'var(--c-ink)', boxShadow: focused ? '0 0 0 3px var(--c-white)' : undefined }}
    >
      <Icon name={icon} size={24} />
    </div>
  );
}

/** Botão segmentado (TV em direto / Filmes / Séries; Países / Tipos). */
export function Segmented<T extends string | number>({
  options,
  value,
  onChange,
  className = '',
  focusPrefix,
}: {
  options: { value: T; label: string; icon?: IconName }[];
  value: T;
  onChange(v: T): void;
  className?: string;
  focusPrefix?: string;
}) {
  return (
    <div className={`flex h-10 rounded-[10px] border border-[var(--c-field)] ${className}`}>
      {options.map((o, i) => (
        <Segment
          key={String(o.value)}
          focusKey={focusPrefix ? `${focusPrefix}-${o.value}` : undefined}
          first={i === 0}
          last={i === options.length - 1}
          selected={o.value === value}
          label={o.label}
          icon={o.icon}
          onPress={() => onChange(o.value)}
        />
      ))}
    </div>
  );
}

function Segment({ first, last, selected, label, icon, onPress, focusKey }: { first: boolean; last: boolean; selected: boolean; label: string; icon?: IconName; onPress(): void; focusKey?: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div
      ref={ref}
      onClick={onPress}
      className={`relative flex-1 flex items-center justify-center px-3 text-[14px] font-medium whitespace-nowrap ${first ? 'rounded-l-[9px]' : 'border-l border-[var(--c-field)]'} ${
        last ? 'rounded-r-[9px]' : ''
      } ${selected ? 'bg-primary-container text-white' : 'text-[var(--c-ink)]'}`}
      style={focused ? { boxShadow: '0 0 0 3px var(--c-white)', background: selected ? 'var(--c-primary-dim-90)' : 'var(--c-accent-45)', zIndex: 1 } : undefined}
    >
      {(icon || selected) && <Icon name={icon ?? 'check'} size={18} className="mr-2" />}
      {label}
    </div>
  );
}
