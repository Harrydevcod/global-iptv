import { useState } from 'react';
import type { Settings as S, Engine } from '../core/storage';
import type { LiveFormat, XtreamAccount } from '../core/xtream';
import { avplayAvailable } from '../player/avplay';
import { deviceLabel, platform } from '../platform/platform';
import { clamp, useKeys } from '../keys';

interface Props {
  settings: S;
  account: XtreamAccount;
  onChange(s: S): void;
  onLogout(): void;
  onClose(): void;
}

const formats: LiveFormat[] = ['ts', 'm3u8'];
const engines: Engine[] = ['auto', 'avplay', 'html5'];
const engineLabel: Record<Engine, string> = { auto: 'Automático', avplay: 'AVPlay (Samsung)', html5: 'HTML5' };

export function SettingsScreen({ settings, account, onChange, onLogout, onClose }: Props) {
  const [row, setRow] = useState(0);
  const rows = ['format', 'engine', 'logout', 'close'] as const;

  function cycle<T>(list: T[], value: T, delta: number): T {
    return list[(list.indexOf(value) + delta + list.length) % list.length];
  }

  useKeys((key) => {
    if (key === 'back') return onClose();
    if (key === 'up') return setRow((r) => clamp(r - 1, 0, rows.length - 1));
    if (key === 'down') return setRow((r) => clamp(r + 1, 0, rows.length - 1));
    const d = key === 'left' ? -1 : key === 'right' || key === 'ok' ? 1 : 0;
    if (!d) return false;
    const r = rows[row];
    if (r === 'format') return onChange({ ...settings, format: cycle(formats, settings.format, d) });
    if (r === 'engine') return onChange({ ...settings, engine: cycle(engines, settings.engine, d) });
    if (key !== 'ok') return;
    if (r === 'logout') return onLogout();
    return onClose();
  });

  const item = (i: number, label: string, value?: string) => (
    <div className={`flex items-center justify-between rounded-xl px-8 py-6 mb-4 text-3xl ${row === i ? 'focus-ring bg-ink-700' : 'bg-ink-800'}`}>
      <span>{label}</span>
      {value && <span className="text-accent">‹ {value} ›</span>}
    </div>
  );

  let host = '';
  try {
    host = new URL(account.server).host;
  } catch {
    host = '';
  }

  return (
    <div className="w-full h-full flex items-center justify-center bg-ink-950">
      <div className="w-[1100px]">
        <h1 className="text-5xl font-bold mb-10">Opções e teste</h1>
        {item(0, 'Formato do direto', settings.format === 'ts' ? 'MPEG-TS' : 'HLS (m3u8)')}
        {item(1, 'Motor do leitor', engineLabel[settings.engine])}
        {item(2, 'Terminar sessão')}
        {item(3, 'Fechar')}
        <div className="mt-10 text-2xl text-slate-400 leading-relaxed">
          <p>Plataforma: {platform}{avplayAvailable() ? ' · AVPlay disponível' : ''}</p>
          <p>Aparelho: {deviceLabel()}</p>
          <p>Conta: {account.username} em {host}</p>
          <p>Versão: {__APP_VERSION__}</p>
        </div>
      </div>
    </div>
  );
}
