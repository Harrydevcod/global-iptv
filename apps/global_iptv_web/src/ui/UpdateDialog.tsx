import { useEffect } from 'react';
import { useBack } from '../app/back';
import { Button } from './Button';
import { FocusContext, setFocus, useTv } from './focus';
import { Icon } from './Icon';
import { tr } from '../i18n';
import type { Release } from '../core/changelog';

// Janela "Nova versão" (como tv/update_dialog.dart na app Android) e
// "Novidades" depois de atualizar.

export function UpdateDialog({
  title,
  text,
  releases,
  primary,
  secondary,
  onClose,
}: {
  title: string;
  text?: string;
  releases: Release[];
  primary: { label: string; onPress(): void };
  secondary?: { label: string; onPress(): void };
  onClose(): void;
}) {
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusKey: 'update-dialog', isFocusBoundary: true, trackChildren: true, focusable: true, scroll: false });
  useEffect(() => {
    const t = setTimeout(() => setFocus('update-primary'), 0);
    return () => clearTimeout(t);
  }, []);
  useBack(() => {
    onClose();
    return true;
  });
  return (
    <FocusContext.Provider value={focusKey}>
      <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center" style={{ background: 'var(--c-black-70)', zIndex: 45 }}>
        <div ref={ref} className="w-[620px] rounded-[20px] bg-surface p-7" style={{ border: '1px solid var(--c-white-13)' }}>
          <div className="flex items-center">
            <div className="w-11 h-11 rounded-full flex items-center justify-center" style={{ background: 'var(--c-accent-18)' }}>
              <Icon name="system_update" size={26} style={{ color: 'var(--c-accent)' }} />
            </div>
            <div className="ml-4 min-w-0">
              <div className="text-[22px] font-bold">{title}</div>
              {text && <div className="text-[14px] text-muted">{text}</div>}
            </div>
          </div>
          <div className="mt-4 max-h-[300px] overflow-y-auto">
            {releases.map((r) => (
              <div key={r.version} className="mb-3">
                {releases.length > 1 && <div className="text-[13px] font-bold text-primary">{tr('Versão {0}', r.version)}</div>}
                {r.notes.map((n, i) => (
                  <div key={i} className="mt-1 flex text-[15px] leading-snug">
                    <span className="flex-none w-5 text-accent">•</span>
                    <span>{n}</span>
                  </div>
                ))}
              </div>
            ))}
            {!releases.some((r) => r.notes.length) && <div className="text-[14px] text-muted">{tr('Melhorias e correções.')}</div>}
          </div>
          <div className="mt-5 flex">
            <Button focusKey="update-primary" icon="system_update" label={primary.label} onPress={primary.onPress} />
            {secondary && (
              <>
                <div className="w-3" />
                <Button variant="outlined" label={secondary.label} onPress={secondary.onPress} />
              </>
            )}
          </div>
        </div>
      </div>
    </FocusContext.Provider>
  );
}
