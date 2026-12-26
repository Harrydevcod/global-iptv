import { useEffect, useState } from 'react';
import { useBack } from '../app/back';
import { keyOf } from '../platform/platform';
import { FocusContext, setFocus, useTv } from './focus';
import { Icon } from './Icon';
import { tr } from '../i18n';

// PIN de 4 algarismos (lib/tv/pin_dialog.dart): números do comando ou teclado no ecrã.

function Key({ label, onPress, focusKey, wide }: { label: React.ReactNode; onPress(): void; focusKey?: string; wide?: boolean }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div
      ref={ref}
      onClick={onPress}
      className="flex items-center justify-center h-12 rounded-xl text-[20px] font-bold m-1"
      style={{ width: wide ? 112 : 64, background: focused ? 'var(--c-primary-container)' : 'var(--c-surface-focus)', boxShadow: focused ? '0 0 0 3px var(--c-white)' : undefined }}
    >
      {label}
    </div>
  );
}

export function PinDialog({ title, text, onSubmit, onClose }: { title: string; text?: string; onSubmit(pin: string): boolean; onClose(): void }) {
  const [pin, setPin] = useState('');
  const [error, setError] = useState('');
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusKey: 'pin-dialog', isFocusBoundary: true, trackChildren: true, focusable: true, scroll: false });

  const add = (d: string) => {
    setError('');
    setPin((p) => {
      const next = (p + d).slice(0, 4);
      if (next.length === 4) {
        setTimeout(() => {
          if (!onSubmit(next)) {
            setError(tr('PIN errado. Tente de novo.'));
            setPin('');
          }
        }, 120);
      }
      return next;
    });
  };

  useEffect(() => {
    const t = setTimeout(() => setFocus('pin-5'), 0);
    const onKey = (e: KeyboardEvent) => {
      const k = keyOf(e);
      if (k && k.startsWith('digit')) {
        e.preventDefault();
        add(k.slice(5));
      }
    };
    window.addEventListener('keydown', onKey);
    return () => {
      clearTimeout(t);
      window.removeEventListener('keydown', onKey);
    };
  }, []);

  useBack(() => {
    onClose();
    return true;
  });

  return (
    <FocusContext.Provider value={focusKey}>
      <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center" style={{ background: 'var(--c-black-60)', zIndex: 40 }}>
        <div ref={ref} className="w-[380px] rounded-[20px] bg-surface p-6 flex flex-col items-center" style={{ border: '1px solid var(--c-white-13)' }}>
          <Icon name="lock" size={32} style={{ color: 'var(--c-primary)' }} />
          <div className="mt-2 text-[20px] font-bold">{title}</div>
          {text && <div className="mt-1 text-[14px] text-muted text-center">{text}</div>}
          <div className="mt-4 flex">
            {[0, 1, 2, 3].map((i) => (
              <div key={i} className="w-4 h-4 rounded-full mx-2" style={{ background: i < pin.length ? 'var(--c-accent)' : 'var(--c-white-20)' }} />
            ))}
          </div>
          <div className="mt-2 h-5 text-[13px] text-[var(--c-danger)]">{error}</div>
          <div className="mt-2 flex flex-wrap justify-center w-[216px]">
            {['1', '2', '3', '4', '5', '6', '7', '8', '9'].map((d) => (
              <Key key={d} focusKey={`pin-${d}`} label={d} onPress={() => add(d)} />
            ))}
            <Key label={<Icon name="arrow_back" size={22} />} onPress={() => setPin((p) => p.slice(0, -1))} />
            <Key focusKey="pin-0" label="0" onPress={() => add('0')} />
            <Key label={<Icon name="close" size={22} />} onPress={onClose} />
          </div>
          <div className="mt-3 text-[12px] text-muted">{tr('Pode usar os números do comando.')}</div>
        </div>
      </div>
    </FocusContext.Provider>
  );
}
