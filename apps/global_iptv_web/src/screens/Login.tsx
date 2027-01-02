import { useState } from 'react';
import { useApp } from '../app/state';
import { defaultServer } from '../core/storage';
import { cleanServerInput, XtreamClient, XtreamError } from '../core/xtream';
import { wrapUrl } from '../platform/platform';
import { AppBar } from '../ui/AppBar';
import { Button, Segmented } from '../ui/Button';
import { FocusContext, setFocus, useInitialFocus, useTv } from '../ui/focus';
import { TextField } from '../ui/TextField';
import { loginRelay, type PhoneAccount } from '../core/phoneLogin';
import { PhoneLoginPanel } from './PhoneLoginPanel';
import { tr } from '../i18n';

// "Fontes Xtream" > "Ligue o seu provedor" (loginView em lib/xtream_screen.dart).
/** [fresh]: formulário vazio ("Adicionar conta"), sem a conta em uso. */
export function Login({ fresh }: { fresh?: boolean }) {
  const app = useApp();
  const current = fresh ? null : app.account;
  const [name, setName] = useState('');
  const [server, setServer] = useState(current?.server ?? defaultServer);
  const [username, setUsername] = useState(current?.username ?? '');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [phone, setPhone] = useState(false);
  const [mode, setMode] = useState<'xtream' | 'm3u'>(current?.m3u ? 'm3u' : 'xtream');
  const [listUrl, setListUrl] = useState(current?.m3u ? current.server : '');
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });
  useInitialFocus(server ? 'login-user' : 'login-server');

  /** Valida e guarda a conta; devolve a mensagem de erro (ou null se ligou). */
  async function connect(account: { server: string; username: string; password: string; name: string; m3u?: boolean }): Promise<string | null> {
    try {
      const client = new XtreamClient(account, undefined, wrapUrl);
      await client.login();
      app.login(account, client);
      return null;
    } catch (e) {
      return e instanceof XtreamError ? e.message : tr('Não foi possível ligar.');
    }
  }

  async function login() {
    if (busy) return;
    setError('');
    setBusy(true);
    if (mode === 'm3u') {
      // Ligação get.php com utilizador e palavra-passe: é uma conta Xtream (mais completa).
      const c = cleanServerInput(listUrl);
      const xtream = /\/get\.php/i.test(listUrl) && c.username && c.password;
      const err = xtream
        ? await connect({ server: c.server, username: c.username!, password: c.password!, name: name.trim() })
        : await connect({ server: listUrl.trim(), username: '', password: '', name: name.trim(), m3u: true });
      if (err) {
        setError(err);
        setBusy(false);
      }
      return;
    }
    const clean = tidyServer();
    const err = await connect({ server: clean.server, username: (clean.username ?? username).trim(), password: clean.password ?? password, name: name.trim() });
    if (err) {
      setError(err);
      setBusy(false);
    }
  }

  // Conta enviada pelo telemóvel: preenche o formulário (sem a palavra-passe à vista) e liga.
  async function fromPhone(a: PhoneAccount): Promise<string | null> {
    const c = cleanServerInput(a.server);
    setServer(c.server);
    setUsername(a.username.trim());
    setPassword(a.password);
    if (a.name) setName(a.name.trim());
    return connect({ server: c.server, username: a.username.trim(), password: a.password, name: a.name.trim() });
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
            <Segmented
              className="mt-5"
              focusPrefix="login-mode"
              value={mode}
              onChange={(m) => {
                setMode(m);
                setError('');
              }}
              options={[
                { value: 'xtream', label: tr('Conta Xtream'), icon: 'person' },
                { value: 'm3u', label: tr('Lista M3U'), icon: 'view_list' },
              ]}
            />
            {mode === 'xtream' ? (
              <div className="mt-4 space-y-3">
                <TextField label={tr('Nome da fonte (opcional)')} value={name} onChange={setName} maxLength={80} />
                <TextField focusKey="login-server" label={tr('Servidor')} type="url" value={server} onChange={setServer} onSubmit={tidyServer} />
                <TextField focusKey="login-user" label={tr('Utilizador')} value={username} onChange={setUsername} />
                <TextField focusKey="login-pass" reveal label={tr('Palavra-passe')} value={password} onChange={setPassword} onSubmit={login} />
              </div>
            ) : (
              <div className="mt-4 space-y-3">
                <TextField label={tr('Nome da fonte (opcional)')} value={name} onChange={setName} maxLength={80} />
                <TextField focusKey="login-m3u" label={tr('Endereço da lista M3U')} type="url" value={listUrl} onChange={setListUrl} onSubmit={login} />
                <div className="text-[13px] text-muted">{tr('Canais, filmes e séries da lista. Sem guia de TV nem Ver de novo, que só existem nas contas Xtream.')}</div>
              </div>
            )}
            <div className="mt-3 text-[14px]">{tr('Use HTTPS quando disponível. Em HTTP, os dados podem ser lidos na rede.')}</div>
            {error && <div className="mt-3 text-[14px] text-[var(--c-danger-strong)]">{error}</div>}
            <div className="mt-5">
              <Button full label={busy ? tr('A ligar…') : tr('Ligar')} disabled={busy} onPress={login} />
            </div>
            {loginRelay && (
              <div className="mt-3">
                <Button full focusKey="login-phone" variant="outlined" icon="qr_code" label={tr('Entrar com o telemóvel')} onPress={() => setPhone(true)} />
              </div>
            )}
          </div>
        </div>
      </div>
      {phone && (
        <PhoneLoginPanel
          server={cleanServerInput(server).server}
          onAccount={fromPhone}
          onClose={() => {
            setPhone(false);
            setTimeout(() => setFocus('login-phone'), 0);
          }}
        />
      )}
    </FocusContext.Provider>
  );
}
