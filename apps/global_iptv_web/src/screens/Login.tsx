import { useState } from 'react';
import { useApp } from '../app/state';
import { defaultServer } from '../core/storage';
import { cleanServerInput, XtreamClient, XtreamError } from '../core/xtream';
import { wrapUrl } from '../platform/platform';
import { AppBar } from '../ui/AppBar';
import { Button } from '../ui/Button';
import { FocusContext, useInitialFocus, useTv } from '../ui/focus';
import { PasswordField, TextField } from '../ui/TextField';
import { tr } from '../i18n';

// "Fontes Xtream" > "Ligue o seu provedor" (loginView em lib/xtream_screen.dart).
export function Login() {
  const app = useApp();
  const [name, setName] = useState('');
  const [server, setServer] = useState(app.account?.server ?? defaultServer);
  const [username, setUsername] = useState(app.account?.username ?? '');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });
  useInitialFocus(server ? 'login-user' : 'login-server');

  async function login() {
    if (busy) return;
    setError('');
    setBusy(true);
    try {
      const clean = tidyServer();
      const account = { server: clean.server, username: (clean.username ?? username).trim(), password: clean.password ?? password, name: name.trim() };
      const client = new XtreamClient(account, undefined, wrapUrl);
      await client.login();
      app.login(account, client);
    } catch (e) {
      setError(e instanceof XtreamError ? e.message : tr('Não foi possível ligar.'));
      setBusy(false);
    }
  }

  // Ao fechar o teclado do servidor: arruma o endereço e, se for uma ligação
  // M3U/Xtream completa, preenche também utilizador e palavra-passe.
  const tidyServer = () => {
    const c = cleanServerInput(server);
    setServer(c.server);
    if (c.username) setUsername(c.username);
    if (c.password) setPassword(c.password);
    return c;
  };

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="w-full h-full flex flex-col">
        <AppBar title={tr('Fontes Xtream')} onBack={app.back} />
        <div className="flex-1 flex items-center justify-center overflow-y-auto">
          <div className="w-[520px] p-6">
            <div className="text-[28px] font-bold">{tr('Ligue o seu provedor')}</div>
            <div className="mt-3 text-[14px]">{tr('A fonte será validada e guardada neste dispositivo.')}</div>
            <div className="mt-6 space-y-3">
              <TextField label={tr('Nome da fonte (opcional)')} value={name} onChange={setName} maxLength={80} />
              <TextField focusKey="login-server" label={tr('Servidor')} type="url" value={server} onChange={setServer} onSubmit={tidyServer} />
              <TextField focusKey="login-user" label={tr('Utilizador')} value={username} onChange={setUsername} />
              <PasswordField focusKey="login-pass" label={tr('Palavra-passe')} value={password} onChange={setPassword} onSubmit={login} />
            </div>
            <div className="mt-3 text-[14px]">{tr('Use HTTPS quando disponível. Em HTTP, os dados podem ser lidos na rede.')}</div>
            {error && <div className="mt-3 text-[14px] text-[#ff5252]">{error}</div>}
            <div className="mt-5">
              <Button full label={busy ? tr('A ligar…') : tr('Ligar')} disabled={busy} onPress={login} />
            </div>
          </div>
        </div>
      </div>
    </FocusContext.Provider>
  );
}
