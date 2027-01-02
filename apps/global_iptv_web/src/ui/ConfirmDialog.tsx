import { useEffect, type ReactNode } from 'react';
import { useBack } from '../app/back';
import { Button } from './Button';
import { FocusContext, setFocus, useTv } from './focus';
import { Icon } from './Icon';
import type { IconName } from './icons';

// Janela curta de confirmação ou de resultado (OK / Cancelar). Return fecha.
export type DialogTone = 'ok' | 'bad' | 'info';

export interface DialogSpec {
  icon: IconName;
  tone?: DialogTone;
  title: string;
  text?: string;
  /** Linhas extra (ex.: uma por chave recebida). */
  lines?: { text: string; tone?: DialogTone }[];
  primary: { label: string; icon?: IconName; onPress(): void };
  secondary?: { label: string; onPress(): void };
  /** Foco inicial no 2.º botão (para ações que apagam). */
  focusSecondary?: boolean;
}

const toneColor = (t: DialogTone | undefined): string => (t === 'bad' ? 'var(--c-accent)' : t === 'ok' ? 'var(--c-primary)' : 'var(--c-muted)');

export function ConfirmDialog({ spec, onClose, children }: { spec: DialogSpec; onClose(): void; children?: ReactNode }) {
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusKey: 'confirm-dialog', isFocusBoundary: true, trackChildren: true, focusable: true, scroll: false });
  useEffect(() => {
    const t = setTimeout(() => setFocus(spec.focusSecondary && spec.secondary ? 'confirm-secondary' : 'confirm-primary'), 0);
    return () => clearTimeout(t);
  }, [spec]);
  useBack(() => {
    onClose();
    return true;
  });
  return (
    <FocusContext.Provider value={focusKey}>
      <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center" style={{ background: 'var(--c-black-70)', zIndex: 45 }}>
        <div ref={ref} className="w-[560px] rounded-[20px] bg-surface p-7" style={{ border: '1px solid var(--c-white-13)' }}>
          <div className="flex items-center">
            <div className="w-11 h-11 flex-none rounded-full flex items-center justify-center" style={{ background: 'var(--c-white-13)' }}>
              <Icon name={spec.icon} size={26} style={{ color: toneColor(spec.tone) }} />
            </div>
            <div className="ml-4 min-w-0 text-[22px] font-bold">{spec.title}</div>
          </div>
          {spec.text && <div className="mt-4 text-[15px] leading-snug">{spec.text}</div>}
          {spec.lines?.map((l, i) => (
            <div key={i} className="mt-2 flex text-[15px] leading-snug">
              <span className="flex-none w-5" style={{ color: toneColor(l.tone) }}>•</span>
              <span>{l.text}</span>
            </div>
          ))}
          {children}
          <div className="mt-6 flex">
            <Button focusKey="confirm-primary" icon={spec.primary.icon} label={spec.primary.label} onPress={spec.primary.onPress} />
            {spec.secondary && (
              <>
                <div className="w-3" />
                <Button focusKey="confirm-secondary" variant="outlined" label={spec.secondary.label} onPress={spec.secondary.onPress} />
              </>
            )}
          </div>
        </div>
      </div>
    </FocusContext.Provider>
  );
}
