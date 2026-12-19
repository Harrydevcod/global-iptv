import type { ReactNode } from 'react';
import { useApp, useLibraryVersion } from '../app/state';
import type { Engine } from '../core/storage';
import type { LiveFormat } from '../core/xtream';
import { avplayAvailable } from '../player/avplay';
import { deviceLabel } from '../platform/platform';
import { AppBar } from '../ui/AppBar';
import { Button, Segmented } from '../ui/Button';
import { FocusContext, useInitialFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import type { IconName } from '../ui/icons';

// Definições (como o ecrã de Definições da app Android TV, só com o que
// faz sentido na Samsung).

function Section({ title, children }: { title: string; children: ReactNode }) {
  return (
    <div className="mt-6">
      <div className="mb-2 text-[14px] font-bold tracking-[0.5px] text-primary">{title}</div>
      <div className="rounded-[14px] bg-surface px-5 py-2" style={{ border: '1px solid rgba(255,255,255,0.13)' }}>
        {children}
      </div>
    </div>
  );
}

function Row({ icon, title, subtitle, children }: { icon: IconName; title: string; subtitle?: string; children?: ReactNode }) {
  return (
    <div className="flex items-center min-h-[64px] py-2">
      <Icon name={icon} size={24} style={{ color: '#b6bfd3' }} />
      <div className="ml-4 flex-1 min-w-0">
        <div className="text-[16px]">{title}</div>
        {subtitle && <div className="text-[13px] text-muted ellipsis">{subtitle}</div>}
      </div>
      {children && <div className="ml-4 flex-none">{children}</div>}
    </div>
  );
}

export function SettingsScreen() {
  const app = useApp();
  useLibraryVersion();
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });
  useInitialFocus(app.account ? 'fmt-ts' : 'set-login');
  const s = app.settings;
  let host = '';
  try {
    host = app.account ? new URL(app.account.server).host : '';
  } catch {
    host = '';
  }
  const recents = app.library?.recents.length ?? 0;

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="w-full h-full flex flex-col">
        <AppBar title="Definições" onBack={app.back} />
        <div className="flex-1 overflow-y-auto">
          <div className="w-[760px] mx-auto pb-10">
            <Section title="Conta">
              {app.account ? (
                <Row icon="person" title={app.account.name || app.account.username} subtitle={`${app.account.username} · ${host}`}>
                  <Button variant="outlined" icon="logout" label="Terminar sessão" onPress={app.logout} />
                </Row>
              ) : (
                <Row icon="person" title="Sem conta ligada">
                  <Button focusKey="set-login" icon="link" label="Ligar Xtream" onPress={() => app.push({ name: 'login' })} />
                </Row>
              )}
            </Section>
            <Section title="Leitor">
              <Row icon="smart_display" title="Formato do direto" subtitle="TS abre mais depressa; HLS ajuda em redes instáveis.">
                <Segmented<LiveFormat>
                  className="w-[240px]"
                  focusPrefix="fmt"
                  value={s.format}
                  onChange={(format) => app.setSettings({ ...s, format })}
                  options={[
                    { value: 'ts', label: 'TS' },
                    { value: 'm3u8', label: 'HLS' },
                  ]}
                />
              </Row>
              <Row icon="speed" title="Motor de vídeo" subtitle={avplayAvailable() ? 'AVPlay é o leitor da Samsung (recomendado).' : 'AVPlay só existe nas TVs Samsung.'}>
                <Segmented<Engine>
                  className="w-[330px]"
                  value={s.engine}
                  onChange={(engine) => app.setSettings({ ...s, engine })}
                  options={[
                    { value: 'auto', label: 'Auto' },
                    { value: 'avplay', label: 'AVPlay' },
                    { value: 'html5', label: 'HTML5' },
                  ]}
                />
              </Row>
            </Section>
            <Section title="Privacidade">
              <Row icon="visibility_off" title="Modo anónimo" subtitle="Até fechar a app, os canais vistos não ficam no histórico.">
                <Segmented<number>
                  className="w-[200px]"
                  value={app.privateMode ? 1 : 0}
                  onChange={(v) => app.setPrivateMode(v === 1)}
                  options={[
                    { value: 0, label: 'Não' },
                    { value: 1, label: 'Sim' },
                  ]}
                />
              </Row>
              <Row icon="history" title="Vistos recentemente" subtitle={recents ? `${recents} canais no histórico` : 'Histórico vazio'}>
                <Button
                  variant="outlined"
                  label="Apagar histórico"
                  disabled={!recents}
                  onPress={() => {
                    app.library?.clearRecents();
                    app.toast('Histórico apagado.');
                  }}
                />
              </Row>
            </Section>
            <Section title="Sobre">
              <Row icon="info" title="GLOBAL IPTV para Samsung" subtitle={`Versão ${__APP_VERSION__}`} />
              <Row icon="tv" title="Aparelho" subtitle={deviceLabel()} />
            </Section>
          </div>
        </div>
      </div>
    </FocusContext.Provider>
  );
}
