import { useState } from 'react';
import { useApp } from '../app/state';
import { accountId, forgetAccount, loadAccounts } from '../core/storage';
import { XtreamClient, XtreamError, type XtreamAccount } from '../core/xtream';
import { wrapUrl } from '../platform/platform';
import { AppBar } from '../ui/AppBar';
import { Button } from '../ui/Button';
import { FocusContext, setFocus, useInitialFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import { Spinner } from '../ui/Spinner';
import { tr } from '../i18n';

// "Contas Xtream" (como na app Android): trocar, adicionar, verificar e remover.

function hostOf(server: string): string {
  try {
    return new URL(server).host;
  } catch {
    return server;
  }
}

function dateLabel(d: Date): string {
  const p = (n: number) => String(n).padStart(2, '0');
  return `${p(d.getDate())}/${p(d.getMonth() + 1)}/${d.getFullYear()}`;
}

type Check = { busy: true } | { busy: false; ok: boolean; text: string };

export function Accounts() {
  const app = useApp();
  const [list, setList] = useState(loadAccounts);
  const [checks, setChecks] = useState<Record<string, Check>>({});
  const [confirm, setConfirm] = useState<string | null>(null);
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });
  const activeId = app.account ? accountId(app.account) : '';
  useInitialFocus(list.length ? `acc-use-0` : 'acc-add');

  const setCheck = (id: string, c: Check) => setChecks((m) => ({ ...m, [id]: c }));

  async function check(a: XtreamAccount): Promise<boolean> {
    const id = accountId(a);
    setCheck(id, { busy: true });
    try {
      const info = await new XtreamClient(a, undefined, wrapUrl).login();
      const parts = [info.status && info.status.toLowerCase() !== 'active' ? info.status : tr('Ativa')];
      if (info.expiresAt) parts.push(tr('expira a {0}', dateLabel(info.expiresAt)));
      if (info.maxConnections) parts.push(tr('até {0} ligações', info.maxConnections));
      setCheck(id, { busy: false, ok: true, text: parts.join(' · ') });
      return true;
    } catch (e) {
      setCheck(id, { busy: false, ok: false, text: e instanceof XtreamError ? e.message : tr('Não foi possível ligar.') });
      return false;
    }
  }

  async function use(a: XtreamAccount) {
    if (accountId(a) === activeId) return app.back();
    if (await check(a)) app.login(a, new XtreamClient(a, undefined, wrapUrl));
  }

  function remove(a: XtreamAccount, i: number) {
    const id = accountId(a);
    if (confirm !== id) return setConfirm(id);
    forgetAccount(id);
    setConfirm(null);
    if (id === activeId) app.logout();
    const next = loadAccounts();
    setList(next);
    app.toast(tr('Conta removida desta TV.'));
    setTimeout(() => setFocus(next.length ? `acc-use-${Math.min(i, next.length - 1)}` : 'acc-add'), 0);
  }

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="w-full h-full flex flex-col">
        <AppBar title={tr('Contas Xtream')} onBack={app.back} />
        <div className="flex-1 overflow-y-auto">
          <div className="w-[760px] mx-auto pb-10 pt-4">
            <div className="text-[13px] text-muted">{tr('Contas guardadas nesta TV. Favoritos, recentes e "continuar a ver" ficam separados por conta.')}</div>
            {list.map((a, i) => {
              const id = accountId(a);
              const c = checks[id];
              const active = id === activeId;
              return (
                <div key={id} className="mt-3 rounded-[14px] bg-surface px-5 py-3 flex items-center" style={{ border: `1px solid ${active ? 'var(--c-accent)' : 'var(--c-white-13)'}` }}>
                  <Icon name="person" size={28} style={{ color: active ? 'var(--c-accent)' : 'var(--c-muted)' }} />
                  <div className="ml-4 flex-1 min-w-0">
                    <div className="text-[17px] ellipsis">
                      {a.name || a.username}
                      {active && <span className="ml-2 text-[13px] text-accent">{tr('Ativa')}</span>}
                    </div>
                    <div className="text-[13px] text-muted ellipsis">{`${a.username} · ${hostOf(a.server)}`}</div>
                    {c && (
                      <div className={`text-[13px] ${c.busy ? 'text-muted' : c.ok ? 'text-[var(--c-ok)]' : 'text-[var(--c-danger)]'}`}>
                        {c.busy ? (
                          <span className="flex items-center">
                            <Spinner size={16} />
                            <span className="ml-2">{tr('A verificar…')}</span>
                          </span>
                        ) : (
                          c.text
                        )}
                      </div>
                    )}
                  </div>
                  <Button focusKey={`acc-use-${i}`} variant={active ? 'tonal' : 'filled'} label={active ? tr('Em uso') : tr('Usar')} onPress={() => void use(a)} />
                  <div className="w-2" />
                  <Button variant="outlined" label={tr('Verificar')} onPress={() => void check(a)} />
                  <div className="w-2" />
                  <Button variant="outlined" label={confirm === id ? tr('Confirmar') : tr('Remover')} onPress={() => remove(a, i)} />
                </div>
              );
            })}
            {!list.length && <div className="mt-6 text-[15px] text-muted">{tr('Ainda não há contas guardadas.')}</div>}
            <div className="mt-5 flex">
              <Button focusKey="acc-add" icon="add" label={tr('Adicionar conta')} onPress={() => app.push({ name: 'login', fresh: true })} />
              {app.client && (
                <>
                  <div className="w-3" />
                  <Button icon="speed" variant="outlined" label={tr('Testar a fonte')} onPress={() => app.push({ name: 'sourceTest' })} />
                </>
              )}
            </div>
          </div>
        </div>
      </div>
    </FocusContext.Provider>
  );
}
