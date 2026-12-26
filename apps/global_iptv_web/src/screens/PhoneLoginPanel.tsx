import qrcode from 'qrcode-generator';
import { useEffect, useMemo, useState } from 'react';
import { createPortal } from 'react-dom';
import { useBack } from '../app/back';
import { lang, tr } from '../i18n';
import { PhoneLoginSession, type PhoneAccount, type PhoneMode } from '../core/phoneLogin';
import { Button } from '../ui/Button';
import { FocusContext, setFocus, useTv } from '../ui/focus';
import { Spinner } from '../ui/Spinner';

// Painel "Entrar com o telemóvel" (como lib/tv/phone_login na app Android, mas
// através do intermediário na internet, porque a app da TV não abre servidor).

export function Qr({ text, size, level = 'M' }: { text: string; size: number; level?: 'L' | 'M' }) {
  const svg = useMemo(() => {
    const qr = qrcode(0, level);
    // A biblioteca só aceita bytes: passa o texto já em UTF-8 (acentos do diagnóstico).
    qr.addData(unescape(encodeURIComponent(text)));
    qr.make();
    return qr.createSvgTag({ cellSize: 4, margin: 0, scalable: true }).replace('<svg ', '<svg width="100%" height="100%" ');
  }, [text, level]);
  return <div style={{ width: size, height: size }} dangerouslySetInnerHTML={{ __html: svg }} />;
}

type State<T> = { kind: 'starting' } | { kind: 'waiting'; s: PhoneLoginSession<T> } | { kind: 'connecting' } | { kind: 'error'; text: string };

export function PhoneLoginPanel({ server, onAccount, onClose }: { server: string; onAccount(a: PhoneAccount): Promise<string | null>; onClose(): void }) {
  return (
    <PhonePanel<PhoneAccount>
      title={tr('Entrar com o telemóvel')}
      steps={[
        tr('1. Aponte a câmara do telemóvel ao código QR.'),
        tr('2. Escreva o utilizador e a palavra-passe no telemóvel.'),
        tr('3. Carregue em "Enviar para a TV". A TV liga a conta sozinha.'),
      ]}
      busyText={tr('Dados recebidos. A ligar a conta…')}
      server={server}
      onData={onAccount}
      onClose={onClose}
    />
  );
}

/**
 * QR + espera pelo telemóvel, para qualquer [mode] (conta, legenda, chaves).
 * [onData] devolve o texto de erro ou null (correu bem).
 */
export function PhonePanel<T>({
  title,
  steps,
  busyText,
  server,
  mode,
  parse,
  onData,
  onClose,
}: {
  title: string;
  steps: string[];
  busyText: string;
  server?: string;
  mode?: PhoneMode;
  parse?: (key: Uint8Array, payload: { iv: string; ct: string }) => T | null;
  onData(d: T): Promise<string | null>;
  onClose(): void;
}) {
  const [state, setState] = useState<State<T>>({ kind: 'starting' });
  const [round, setRound] = useState(0);
  const [now, setNow] = useState(Date.now());
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusKey: 'phone-panel', isFocusBoundary: true, trackChildren: true, focusable: true, scroll: false });

  useBack(() => {
    onClose();
    return true;
  });

  useEffect(() => {
    let session: PhoneLoginSession<T> | null = null;
    let alive = true;
    setState({ kind: 'starting' });
    PhoneLoginSession.start<T>({ server, lang: lang(), mode }, undefined, undefined, parse)
      .then(async (s) => {
        session = s;
        if (!alive) return s.stop();
        setState({ kind: 'waiting', s });
        const r = await s.wait();
        if (!alive || r === null) return;
        if (r === 'expired') return setState({ kind: 'error', text: tr('O código expirou. Peça um novo.') });
        if (r === 'bad') return setState({ kind: 'error', text: tr('Os dados recebidos não são válidos. Peça um novo código.') });
        setState({ kind: 'connecting' });
        const err = await onData(r);
        if (alive && err) setState({ kind: 'error', text: err });
      })
      .catch(() => alive && setState({ kind: 'error', text: tr('Não foi possível criar o código. Verifique a internet e tente de novo.') }));
    return () => {
      alive = false;
      session?.stop();
    };
  }, [round]);

  useEffect(() => {
    const t = setInterval(() => setNow(Date.now()), 1000);
    const f = setTimeout(() => setFocus('phone-new'), 0);
    return () => {
      clearInterval(t);
      clearTimeout(f);
    };
  }, []);

  const left = state.kind === 'waiting' ? Math.max(0, Math.round((state.s.expiresAt - now) / 1000)) : 0;
  const mmss = `${Math.floor(left / 60)}:${String(left % 60).padStart(2, '0')}`;

  const host = document.getElementById('root');
  const view = (
    <FocusContext.Provider value={focusKey}>
      <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center" style={{ background: 'var(--c-black-75)', zIndex: 40 }}>
        <div ref={ref} className="w-[860px] rounded-[20px] bg-surface p-8 flex" style={{ border: '1px solid var(--c-white-13)' }}>
          <div className="w-[300px] h-[300px] flex-none rounded-2xl bg-white p-4 flex items-center justify-center">
            {state.kind === 'waiting' ? <Qr text={state.s.url} size={268} /> : state.kind === 'error' ? <div className="text-[64px] text-[var(--c-danger-strong)]">!</div> : <Spinner />}
          </div>
          <div className="ml-8 flex-1 min-w-0 flex flex-col">
            <div className="text-[26px] font-bold">{title}</div>
            <div className="mt-4 text-[16px] leading-relaxed">
              {steps.map((st, i) => (
                <div key={i} className={i ? 'mt-2' : ''}>
                  {st}
                </div>
              ))}
            </div>
            <div className="mt-5 text-[15px] min-h-[44px]">
              {state.kind === 'starting' && <span className="text-muted">{tr('A preparar o código…')}</span>}
              {state.kind === 'waiting' && (
                <span className="text-muted">
                  {tr('À espera do telemóvel…')} · {tr('expira em {0}', mmss)}
                </span>
              )}
              {state.kind === 'connecting' && <span className="text-accent">{busyText}</span>}
              {state.kind === 'error' && <span className="text-[var(--c-danger)]">{state.text}</span>}
            </div>
            <div className="mt-auto text-[12px] text-muted">{tr('Os dados vão cifrados com uma chave que só esta TV conhece e são apagados do intermediário logo a seguir.')}</div>
            <div className="mt-4 flex">
              <Button focusKey="phone-new" icon="refresh" variant="tonal" label={tr('Novo código')} disabled={state.kind === 'connecting'} onPress={() => setRound((r) => r + 1)} />
              <div className="w-3" />
              <Button variant="outlined" label={tr('Fechar')} onPress={onClose} />
            </div>
          </div>
        </div>
      </div>
    </FocusContext.Provider>
  );
  // No #root (escalado) para não ficar cortado dentro de painéis com scroll.
  return host ? createPortal(view, host) : view;
}
