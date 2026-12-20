import qrcode from 'qrcode-generator';
import { useEffect, useMemo, useState } from 'react';
import { useBack } from '../app/back';
import { lang, tr } from '../i18n';
import { PhoneLoginSession, type PhoneAccount } from '../core/phoneLogin';
import { Button } from '../ui/Button';
import { FocusContext, setFocus, useTv } from '../ui/focus';
import { Spinner } from '../ui/Spinner';

// Painel "Entrar com o telemóvel" (como lib/tv/phone_login na app Android, mas
// através do intermediário na internet, porque a app da TV não abre servidor).

function Qr({ text, size }: { text: string; size: number }) {
  const svg = useMemo(() => {
    const qr = qrcode(0, 'M');
    qr.addData(text);
    qr.make();
    return qr.createSvgTag({ cellSize: 4, margin: 0, scalable: true }).replace('<svg ', '<svg width="100%" height="100%" ');
  }, [text]);
  return <div style={{ width: size, height: size }} dangerouslySetInnerHTML={{ __html: svg }} />;
}

type State = { kind: 'starting' } | { kind: 'waiting'; s: PhoneLoginSession } | { kind: 'connecting' } | { kind: 'error'; text: string };

export function PhoneLoginPanel({ server, onAccount, onClose }: { server: string; onAccount(a: PhoneAccount): Promise<string | null>; onClose(): void }) {
  const [state, setState] = useState<State>({ kind: 'starting' });
  const [round, setRound] = useState(0);
  const [now, setNow] = useState(Date.now());
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusKey: 'phone-panel', isFocusBoundary: true, trackChildren: true, focusable: true, scroll: false });

  useBack(() => {
    onClose();
    return true;
  });

  useEffect(() => {
    let session: PhoneLoginSession | null = null;
    let alive = true;
    setState({ kind: 'starting' });
    PhoneLoginSession.start({ server, lang: lang() })
      .then(async (s) => {
        session = s;
        if (!alive) return s.stop();
        setState({ kind: 'waiting', s });
        const r = await s.wait();
        if (!alive || r === null) return;
        if (r === 'expired') return setState({ kind: 'error', text: tr('O código expirou. Peça um novo.') });
        if (r === 'bad') return setState({ kind: 'error', text: tr('Os dados recebidos não são válidos. Peça um novo código.') });
        setState({ kind: 'connecting' });
        const err = await onAccount(r);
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

  return (
    <FocusContext.Provider value={focusKey}>
      <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center" style={{ background: 'rgba(0,0,0,0.75)', zIndex: 40 }}>
        <div ref={ref} className="w-[860px] rounded-[20px] bg-surface p-8 flex" style={{ border: '1px solid rgba(255,255,255,0.13)' }}>
          <div className="w-[300px] h-[300px] flex-none rounded-2xl bg-white p-4 flex items-center justify-center">
            {state.kind === 'waiting' ? <Qr text={state.s.url} size={268} /> : state.kind === 'error' ? <div className="text-[64px] text-[#b00020]">!</div> : <Spinner />}
          </div>
          <div className="ml-8 flex-1 min-w-0 flex flex-col">
            <div className="text-[26px] font-bold">{tr('Entrar com o telemóvel')}</div>
            <div className="mt-4 text-[16px] leading-relaxed">
              <div>{tr('1. Aponte a câmara do telemóvel ao código QR.')}</div>
              <div className="mt-2">{tr('2. Escreva o utilizador e a palavra-passe no telemóvel.')}</div>
              <div className="mt-2">{tr('3. Carregue em "Enviar para a TV". A TV liga a conta sozinha.')}</div>
            </div>
            <div className="mt-5 text-[15px] min-h-[44px]">
              {state.kind === 'starting' && <span className="text-muted">{tr('A preparar o código…')}</span>}
              {state.kind === 'waiting' && (
                <span className="text-muted">
                  {tr('À espera do telemóvel…')} · {tr('expira em {0}', mmss)}
                </span>
              )}
              {state.kind === 'connecting' && <span className="text-accent">{tr('Dados recebidos. A ligar a conta…')}</span>}
              {state.kind === 'error' && <span className="text-[#ff8a80]">{state.text}</span>}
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
}
