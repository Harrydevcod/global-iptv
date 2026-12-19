import { useEffect, useRef, useState } from 'react';
import { XtreamClient, XtreamError, type XtreamAccount } from '../core/xtream';
import { defaultServer } from '../core/storage';
import { exitApp, wrapUrl } from '../platform/platform';
import { clamp, useKeys } from '../keys';
import { Logo } from './Logo';

interface Props {
  initial: XtreamAccount | null;
  onLogin(account: XtreamAccount, client: XtreamClient): void;
}

type Field = 'username' | 'password' | 'submit' | 'advanced' | 'server';

export function Login({ initial, onLogin }: Props) {
  const [server, setServer] = useState(initial?.server ?? defaultServer);
  const [username, setUsername] = useState(initial?.username ?? '');
  const [password, setPassword] = useState(initial?.password ?? '');
  const [advanced, setAdvanced] = useState(!defaultServer);
  const [focus, setFocus] = useState(0);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const refs = useRef<Partial<Record<Field, HTMLElement | null>>>({});

  const fields: Field[] = advanced ? ['server', 'username', 'password', 'submit', 'advanced'] : ['username', 'password', 'submit', 'advanced'];
  const current = fields[clamp(focus, 0, fields.length - 1)];

  useEffect(() => {
    refs.current[current]?.focus();
  }, [current]);

  async function submit() {
    if (busy) return;
    setError('');
    setBusy(true);
    try {
      const account = { server: server.trim(), username: username.trim(), password };
      const client = new XtreamClient(account, undefined, wrapUrl);
      await client.login();
      onLogin(account, client);
    } catch (e) {
      setError(e instanceof XtreamError ? e.message : 'Não foi possível entrar.');
      setBusy(false);
    }
  }

  useKeys((key) => {
    if (key === 'up') return setFocus((f) => clamp(f - 1, 0, fields.length - 1));
    if (key === 'down') return setFocus((f) => clamp(f + 1, 0, fields.length - 1));
    if (key === 'back') {
      // Com o teclado da TV aberto, Voltar só o fecha.
      const el = document.activeElement;
      if (el && el.tagName === 'INPUT' && busy === false && document.hasFocus()) {
        (el as HTMLInputElement).blur();
        return;
      }
      return exitApp();
    }
    if (key === 'ok') {
      if (current === 'submit') return void submit();
      if (current === 'advanced') {
        setAdvanced((a) => !a);
        return setFocus(0);
      }
      // Campo de texto: o OK abre o teclado da TV; ao confirmar, passa ao seguinte.
      return false;
    }
    return false;
  });

  const input = (field: Field, label: string, value: string, set: (v: string) => void, type = 'text') => (
    <label className="block mb-6">
      <span className="block text-2xl text-slate-400 mb-2">{label}</span>
      <input
        ref={(el) => (refs.current[field] = el)}
        type={type}
        value={value}
        autoComplete="off"
        spellCheck={false}
        onChange={(e) => set(e.target.value)}
        onFocus={() => setFocus(fields.indexOf(field))}
        className={`w-full rounded-xl bg-ink-800 px-6 py-4 text-3xl text-white outline-none ${current === field ? 'focus-ring' : ''}`}
      />
    </label>
  );

  return (
    <div className="w-full h-full flex items-center justify-center bg-ink-950" style={{ background: 'radial-gradient(circle at 20% 10%, #10224a 0%, #05070d 55%)' }}>
      <div className="w-[760px] rounded-3xl bg-ink-900 p-14 shadow-2xl border border-ink-700">
        <Logo />
        <p className="text-2xl text-slate-400 mt-4 mb-10">Entre com os dados que recebeu do operador.</p>
        {advanced && input('server', 'Servidor', server, setServer, 'url')}
        {input('username', 'Utilizador', username, setUsername)}
        {input('password', 'Palavra-passe', password, setPassword, 'password')}
        {error && <p className="text-2xl text-red-400 mb-6">{error}</p>}
        <button
          ref={(el) => (refs.current.submit = el)}
          onClick={submit}
          className={`w-full rounded-xl py-5 text-3xl font-semibold text-white ${busy ? 'bg-ink-700' : 'bg-brand'} ${current === 'submit' ? 'focus-ring' : ''}`}
        >
          {busy ? 'A entrar…' : 'Entrar'}
        </button>
        <button
          ref={(el) => (refs.current.advanced = el)}
          onClick={() => setAdvanced((a) => !a)}
          className={`w-full mt-4 rounded-xl py-4 text-2xl text-slate-300 bg-transparent ${current === 'advanced' ? 'focus-ring' : ''}`}
        >
          {advanced ? 'Esconder opções avançadas' : 'Opções avançadas (servidor)'}
        </button>
      </div>
    </div>
  );
}
