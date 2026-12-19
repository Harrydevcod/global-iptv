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
  filled: 'bg-primary text-black',
  outlined: 'text-primary border border-[#cac4d0]',
  text: 'text-primary',
  tonal: 'bg-primary-container text-white',
};

/** Botões Material 3 (40 dp, cantos redondos) com o foco branco de 3 dp da app de TV. */
export function Button({ label, icon, variant = 'filled', onPress, focusKey, className = '', full, disabled }: Props) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: () => !disabled && onPress?.(), focusable: !disabled });
  return (
    <div
      ref={ref}
      onClick={() => !disabled && onPress?.()}
      className={`relative inline-flex items-center justify-center h-10 rounded-full text-[14px] font-medium tracking-[0.1px] select-none whitespace-nowrap ${
        icon ? 'pl-4 pr-6' : 'px-6'
      } ${styles[variant]} ${focused && variant === 'text' ? 'bg-[rgba(167,124,255,0.35)]' : ''} ${full ? 'w-full' : ''} ${
        disabled ? 'opacity-40' : ''
      } ${className}`}
      style={focused ? { boxShadow: '0 0 0 3px #fff', borderColor: 'transparent' } : undefined}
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
      className={`w-10 h-10 rounded-full flex items-center justify-center ${focused ? 'bg-[rgba(167,124,255,0.35)]' : ''} ${active ? 'bg-[rgba(255,152,0,0.15)]' : ''}`}
      style={{ color: color ?? '#e6e1e5', boxShadow: focused ? '0 0 0 3px #fff' : undefined }}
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
    <div className={`flex h-10 rounded-full border border-[#938f99] ${className}`}>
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
      className={`relative flex-1 flex items-center justify-center px-3 text-[14px] font-medium whitespace-nowrap ${first ? 'rounded-l-full' : 'border-l border-[#938f99]'} ${
        last ? 'rounded-r-full' : ''
      } ${selected ? 'bg-primary-container text-white' : 'text-[#e6e1e5]'}`}
      style={focused ? { boxShadow: '0 0 0 3px #fff', background: selected ? 'rgba(130,100,200,0.9)' : 'rgba(255,152,0,0.45)', zIndex: 1 } : undefined}
    >
      {(icon || selected) && <Icon name={icon ?? 'check'} size={18} className="mr-2" />}
      {label}
    </div>
  );
}
