import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { AppContext, type AppState, type Route } from './app/state';
import { handleBack } from './app/back';
import { ChannelLibrary } from './core/library';
import { WatchProgress } from './core/progress';
import { loadAccount, loadSettings, saveAccount, saveSettings, type Settings } from './core/storage';
import { XtreamClient, type XtreamAccount } from './core/xtream';
import { exitApp, keyOf, wrapUrl } from './platform/platform';
import { video, type VideoState } from './player';
import { Catalog } from './screens/Catalog';
import { Home } from './screens/Home';
import { Login } from './screens/Login';
import { LivePlayer } from './screens/Player';
import { SettingsScreen } from './screens/Settings';
import { Details } from './screens/Details';
import { Episodes } from './screens/Episodes';
import { VodPlayer } from './screens/VodPlayer';

function makeClient(a: XtreamAccount | null): XtreamClient | null {
  if (!a) return null;
  try {
    return new XtreamClient(a, undefined, wrapUrl);
  } catch {
    return null;
  }
}

/**
 * Fundo da app. Com vídeo a tocar abre um "buraco" transparente no
 * retângulo do vídeo (o AVPlay da Samsung desenha por baixo da página).
 */
function Backdrop() {
  const host = useRef<HTMLDivElement>(null);
  const [s, setS] = useState<VideoState>(video.state);
  useEffect(() => {
    video.attach(host.current!);
    return video.subscribe(setS);
  }, []);
  const r = s.rect;
  return (
    <>
      {s.active ? (
        <div className="absolute" style={{ left: r.x, top: r.y, width: r.w, height: r.h, boxShadow: '0 0 0 3000px #090e1c' }} />
      ) : (
        <div className="absolute left-0 top-0 w-full h-full bg-bg" />
      )}
      <div ref={host} className="absolute left-0 top-0 w-full h-full overflow-hidden" style={{ visibility: s.active ? 'visible' : 'hidden' }} />
    </>
  );
}

function Toast({ text }: { text: string }) {
  return (
    <div className="absolute left-0 bottom-6 w-full flex justify-center pointer-events-none" style={{ zIndex: 50 }}>
      <div className="max-w-[640px] rounded px-4 py-[14px] text-[14px] text-[#322f35] bg-[#e6e1e5] shadow-lg">{text}</div>
    </div>
  );
}

export function App() {
  const [account, setAccount] = useState<XtreamAccount | null>(loadAccount);
  const [client, setClient] = useState<XtreamClient | null>(() => makeClient(loadAccount()));
  const [settings, setSettingsState] = useState<Settings>(loadSettings);
  const [privateMode, setPrivateMode] = useState(false);
  const [stack, setStack] = useState<Route[]>([{ name: 'home' }]);
  const [toastText, setToastText] = useState('');
  const toastTimer = useRef<ReturnType<typeof setTimeout>>();
  const library = useMemo(() => (client ? new ChannelLibrary(client.accountKey) : null), [client]);
  const progress = useMemo(() => (client ? new WatchProgress(client.accountKey) : null), [client]);

  useEffect(() => video.setEngine(settings.engine), [settings.engine]);

  const toast = useCallback((text: string) => {
    setToastText(text);
    clearTimeout(toastTimer.current);
    toastTimer.current = setTimeout(() => setToastText(''), 3500);
  }, []);

  const back = useCallback(() => {
    setStack((s) => {
      if (s.length > 1) return s.slice(0, -1);
      exitApp();
      return s;
    });
  }, []);

  const state: AppState = {
    account,
    client,
    library,
    progress,
    settings,
    privateMode,
    route: stack[stack.length - 1],
    push: (r) => setStack((s) => [...s, r]),
    replace: (r) => setStack((s) => [...s.slice(0, -1), r]),
    back,
    setSettings: (s) => {
      setSettingsState(s);
      saveSettings(s);
    },
    setPrivateMode,
    login: (a, c) => {
      saveAccount(a);
      setAccount(a);
      setClient(c);
      setStack([{ name: 'home' }, { name: 'catalog', tab: 0 }]);
    },
    logout: () => {
      video.stop();
      saveAccount(null);
      setAccount(null);
      setClient(null);
      setStack([{ name: 'home' }]);
    },
    toast,
  };

  // Voltar: primeiro o ecrã (fechar painéis), depois a pilha de ecrãs.
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (keyOf(e) !== 'back') return;
      const t = e.target as HTMLElement | null;
      if (t && t.tagName === 'INPUT') return;
      e.preventDefault();
      if (!handleBack()) back();
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [back]);

  const route = state.route;
  let screen: JSX.Element;
  if (route.name === 'login') screen = <Login />;
  else if (route.name === 'catalog' && client) screen = <Catalog key={client.accountKey + route.tab} tab={route.tab} search={route.search} />;
  else if (route.name === 'player' && client) screen = <LivePlayer key="player" channels={route.channels} start={route.index} />;
  else if (route.name === 'settings') screen = <SettingsScreen />;
  else if (route.name === 'details' && client) screen = <Details key={route.item.kind + route.item.id} item={route.item} />;
  else if (route.name === 'episodes' && client) screen = <Episodes key={route.series.id} series={route.series} />;
  else if (route.name === 'vod' && client) screen = <VodPlayer key="vod" queue={route.queue} start={route.index} series={route.series} />;
  else screen = <Home />;

  return (
    <AppContext.Provider value={state}>
      <Backdrop />
      <div className="absolute left-0 top-0 w-full h-full">{screen}</div>
      {toastText && <Toast text={toastText} />}
    </AppContext.Provider>
  );
}
