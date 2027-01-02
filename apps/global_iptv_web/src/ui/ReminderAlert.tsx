import { useEffect } from 'react';
import { useBack } from '../app/back';
import type { Reminder } from '../core/reminders';
import { Button } from './Button';
import { FocusContext, setFocus, useTv } from './focus';
import { Icon } from './Icon';
import { tr } from '../i18n';

/** Aviso de lembrete: "Ver agora" ou "Fechar". Fora do leitor. */
export function ReminderAlert({ r, onWatch, onClose }: { r: Reminder; onWatch(): void; onClose(): void }) {
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusKey: 'reminder-alert', isFocusBoundary: true, trackChildren: true, focusable: true, scroll: false });
  useEffect(() => {
    const t = setTimeout(() => setFocus('reminder-watch'), 0);
    const auto = setTimeout(onClose, 90_000);
    return () => {
      clearTimeout(t);
      clearTimeout(auto);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
  useBack(() => {
    onClose();
    return true;
  });
  return (
    <FocusContext.Provider value={focusKey}>
      <div className="absolute left-0 top-0 w-full h-full flex items-end justify-end p-10" style={{ zIndex: 46 }}>
        <div ref={ref} className="w-[520px] rounded-[20px] bg-surface p-6" style={{ border: '1px solid var(--c-accent)', boxShadow: '0 20px 40px -12px var(--c-black-75)' }}>
          <div className="flex items-center">
            <div className="w-11 h-11 rounded-full flex items-center justify-center flex-none" style={{ background: 'var(--c-accent-18)' }}>
              <Icon name="notifications_active" size={26} style={{ color: 'var(--c-accent)' }} />
            </div>
            <div className="ml-4 min-w-0">
              <div className="text-[20px] font-bold ellipsis">{r.title}</div>
              <div className="text-[14px] text-muted ellipsis">{tr('Começa agora em {0}.', r.channel.name)}</div>
            </div>
          </div>
          <div className="mt-5 flex">
            <Button focusKey="reminder-watch" icon="play_arrow" label={tr('Ver agora')} onPress={onWatch} />
            <div className="w-3" />
            <Button variant="outlined" label={tr('Fechar')} onPress={onClose} />
          </div>
        </div>
      </div>
    </FocusContext.Provider>
  );
}
