import { useEffect, useRef, useState } from 'react';
import { useApp } from '../app/state';
import { XtreamClient, XtreamError, type Channel, type Timing } from '../core/xtream';
import { wrapUrl } from '../platform/platform';
import { video } from '../player';
import { AppBar } from '../ui/AppBar';
import { Button } from '../ui/Button';
import { FocusContext, useInitialFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import { Spinner } from '../ui/Spinner';
import { tr } from '../i18n';

// "Testar a fonte" (lib/tv/source_test_screen.dart): mede a conta, os
// catálogos e o arranque do vídeo, sem guardar nada e sem mostrar a conta.

interface Step {
  label: string;
  state: 'wait' | 'run' | 'ok' | 'fail';
  ms?: number;
  bytes?: number;
  detail?: string;
}

const mb = (b: number) => (b < 102400 ? `${Math.max(1, Math.round(b / 1024))} KB` : `${(b / 1048576).toFixed(1).replace('.', ',')} MB`);
const secs = (ms: number) => (ms < 1000 ? `${ms} ms` : `${(ms / 1000).toFixed(1).replace('.', ',')} s`);

/** Lê até [max] bytes do vídeo: tempo até ao 1.º byte e débito. */
async function probeStream(url: string, max = 1_500_000): Promise<{ first: number; ms: number; bytes: number }> {
  const start = performance.now();
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), 12000);
  let first = 0;
  let bytes = 0;
  try {
    const res = await fetch(url, { signal: ctrl.signal, cache: 'no-store' });
    if (!res.ok || !res.body) throw new XtreamError(tr('O servidor respondeu com o erro {0}.', res.status));
    const reader = res.body.getReader();
    while (bytes < max) {
      const { done, value } = await reader.read();
      if (done) break;
      if (!first) first = performance.now() - start;
      bytes += value ? value.length : 0;
    }
    ctrl.abort();
  } catch (e) {
    if (!bytes) throw e instanceof XtreamError ? e : new XtreamError(tr('O vídeo não respondeu.'));
  } finally {
    clearTimeout(timer);
  }
  return { first: Math.round(first), ms: Math.round(performance.now() - start), bytes };
}

export function SourceTest() {
  const app = useApp();
  const [steps, setSteps] = useState<Step[]>([]);
  const [running, setRunning] = useState(false);
  const alive = useRef(true);
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });
  useInitialFocus('test-run');
  useEffect(() => {
    video.stop(); // contas de 1 ligação: o teste do vídeo precisa da ligação livre
    return () => {
      alive.current = false;
    };
  }, []);

  async function run() {
    if (!app.account || running) return;
    setRunning(true);
    const client = new XtreamClient(app.account, undefined, wrapUrl);
    const list: Step[] = [];
    const show = () => alive.current && setSteps(list.map((s) => ({ ...s })));
    let last: Timing | null = null;
    client.onTiming = (t) => (last = t);
    const measure = async <T,>(label: string, fn: () => Promise<T>, detail: (v: T) => string): Promise<T | null> => {
      const s: Step = { label, state: 'run' };
      list.push(s);
      show();
      last = null;
      const t0 = performance.now();
      try {
        const v = await fn();
        s.state = 'ok';
        s.ms = Math.round(performance.now() - t0);
        s.bytes = (last as Timing | null)?.bytes;
        s.detail = detail(v);
        show();
        return v;
      } catch (e) {
        s.state = 'fail';
        s.ms = Math.round(performance.now() - t0);
        s.detail = e instanceof XtreamError ? e.message : tr('Falhou.');
        show();
        return null;
      }
    };
    const ok = await measure(tr('Conta'), () => client.login(), (i) => (i.maxConnections ? tr('até {0} ligações', i.maxConnections) : tr('Ativa')));
    if (ok) {
      await measure(tr('Categorias de TV'), () => client.liveCategories(), (c) => tr('{0} categorias', c.length));
      const channels = await measure(tr('Todos os canais'), () => client.liveStreams(), (c) => tr('{0} canais', c.length));
      await measure(tr('Todos os filmes'), () => client.vodItems('movie'), (c) => tr('{0} filmes', c.length));
      await measure(tr('Todas as séries'), () => client.vodItems('series'), (c) => tr('{0} séries', c.length));
      const ch = (channels as Channel[] | null)?.[0];
      if (ch) {
        await measure(
          tr('Arranque do vídeo (1.º canal)'),
          () => probeStream(wrapUrl(client.liveUrl(ch, app.settings.format))),
          (r) => {
            list[list.length - 1].bytes = r.bytes;
            const mbit = r.ms > r.first ? ((r.bytes * 8) / 1e6 / ((r.ms - r.first) / 1000)).toFixed(1).replace('.', ',') : '?';
            return tr('1.º byte {0} · {1} Mbit/s', secs(r.first), mbit);
          },
        );
      }
    }
    if (alive.current) setRunning(false);
  }

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="w-full h-full flex flex-col">
        <AppBar title={tr('Testar a fonte')} onBack={app.back} />
        <div className="flex-1 overflow-y-auto">
          <div className="w-[760px] mx-auto pb-10 pt-4">
            <div className="text-[13px] text-muted">
              {tr('Mede quanto tempo o servidor demora a responder, o tamanho dos catálogos e o arranque do vídeo. Não guarda nada e não mostra a conta.')}
            </div>
            <div className="mt-4">
              <Button focusKey="test-run" icon={running ? undefined : 'speed'} label={running ? tr('A testar…') : steps.length ? tr('Testar de novo') : tr('Começar o teste')} disabled={running} onPress={() => void run()} />
            </div>
            {steps.length > 0 && (
              <div className="mt-4 rounded-[14px] bg-surface px-5 py-2" style={{ border: '1px solid var(--c-white-13)' }}>
                {steps.map((s, i) => (
                  <div key={i} className="flex items-center min-h-[52px] py-1">
                    <div className="w-7 flex-none">
                      {s.state === 'run' ? <Spinner size={20} /> : s.state === 'ok' ? <Icon name="check_circle" size={20} style={{ color: 'var(--c-ok)' }} /> : s.state === 'fail' ? <Icon name="error_outline" size={20} style={{ color: 'var(--c-danger)' }} /> : null}
                    </div>
                    <div className="ml-3 flex-1 min-w-0">
                      <div className="text-[15px]">{s.label}</div>
                      {s.detail && <div className={`text-[13px] ${s.state === 'fail' ? 'text-[var(--c-danger)]' : 'text-muted'}`}>{s.detail}</div>}
                    </div>
                    <div className="ml-3 flex-none text-right text-[14px]">
                      {s.ms !== undefined && <div>{secs(s.ms)}</div>}
                      {s.bytes ? <div className="text-[12px] text-muted">{mb(s.bytes)}</div> : null}
                    </div>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      </div>
    </FocusContext.Provider>
  );
}
