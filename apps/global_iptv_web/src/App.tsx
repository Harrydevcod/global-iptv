import { clearLists } from './core/catalogStore';
import { loadLive } from './core/liveCache';
import { filterAllowed } from './app/state';
import { onRestartPhase, restartApp } from './core/restartApp';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { avplayLast, onVideoDebug, videoDebug } from './core/videoDebug';
import { uiScale } from './ui/scale';
import { Accounts } from './screens/Accounts';
import { SourceTest } from './screens/SourceTest';
import { AppContext, type AppState, type Route } from './app/state';
import { handleBack } from './app/back';
import { ChannelLibrary } from './core/library';
import { WatchProgress } from './core/progress';
import { ParentalControl } from './core/parental';
import { ProfileStore } from './core/profiles';
import { categoryGenre } from './core/categories';
import { GroupsEditor } from './screens/GroupsEditor';
import { loadGuide } from './core/xmltvSource';
import { applyNight, isNight } from './core/night';
import { logError } from './core/errorLog';
import { Radio } from './screens/Radio';
import { Podcasts } from './screens/Podcasts';
import { Profiles } from './screens/Profiles';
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
import { Search } from './screens/Search';
import { Guide } from './screens/Guide';
import { lang, onLangChange, tr } from './i18n';
import { markBooted, pendingNotes, postpone, postponed, takeSeenVersion, updater } from './core/appUpdate';
import { newer, releasesSince, type Release } from './core/changelog';
import { ReminderAlert } from './ui/ReminderAlert';
import { doesFocusableExist, getCurrentFocusKey, setFocus } from './ui/focus';
import { reminders, type Reminder } from './core/reminders';
import { UpdateDialog } from './ui/UpdateDialog';
import { SubtitleOverlay, TranslateBadge } from './ui/PlayerOptions';
import { ConfirmDialog } from './ui/ConfirmDialog';
import { episodeTitle } from './core/episodeTitle';
import { MINI, miniVod, type MiniVod } from './core/miniVod';
import { belowMinimum, fetchOperator, markSeen, pendingMessages, seenMessages, type OperatorMessage } from './core/operatorConfig';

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
  const [debug, setDebug] = useState(videoDebug);
  useEffect(() => onVideoDebug(setDebug), []);
  const [, tick] = useState(0);
  useEffect(() => {
    if (!debug) return;
    const t = setInterval(() => tick((n) => n + 1), 1000);
    return () => clearInterval(t);
  }, [debug]);
  const strip = debug ? { opacity: 0.45 } : undefined;
  const obj = debug ? host.current?.querySelector('object')?.getBoundingClientRect() : undefined;
  return (
    <>
      {s.active ? (
        // Quatro faixas opacas à volta do retângulo do vídeo (sem sombra gigante,
        // que algumas TVs desenham mal e tapam a imagem da pré-visualização).
        <>
          <div className="absolute left-0 top-0 w-full bg-bg" style={{ ...strip, height: Math.max(0, r.y) }} />
          <div className="absolute left-0 w-full bg-bg" style={{ ...strip, top: r.y + r.h, bottom: 0 }} />
          <div className="absolute left-0 bg-bg" style={{ ...strip, top: r.y, height: r.h, width: Math.max(0, r.x) }} />
          <div className="absolute right-0 bg-bg" style={{ ...strip, top: r.y, height: r.h, left: r.x + r.w }} />
        </>
      ) : (
        <div className="absolute left-0 top-0 w-full h-full bg-bg" />
      )}
      <div ref={host} className="absolute left-0 top-0 w-full h-full overflow-hidden" style={{ visibility: s.active ? 'visible' : 'hidden', zIndex: 0 }} />
      {debug && s.active && (
        <div className="absolute px-2 py-1 text-[12px] leading-snug" style={{ left: r.x + 6, top: r.y + 6, zIndex: 60, background: 'rgba(0,0,0,0.6)', color: '#7CFC00', pointerEvents: 'none' }}>
          <div>{`ecrã ${screen.width}x${screen.height} · janela ${window.innerWidth}x${window.innerHeight} · dpr ${window.devicePixelRatio} · escala ${uiScale.toFixed(3)}`}</div>
          <div>{`caixa ${r.x},${r.y} ${r.w}x${r.h} · enviado ${avplayLast.sent} · ${s.engine} ${avplayLast.state}`}</div>
          <div>{`objeto ${obj ? `${Math.round(obj.left)},${Math.round(obj.top)} ${Math.round(obj.width)}x${Math.round(obj.height)}` : '-'}`}</div>
        </div>
      )}
    </>
  );
}

function Toast({ text }: { text: string }) {
  return (
    <div className="absolute left-0 bottom-6 w-full flex justify-center pointer-events-none" style={{ zIndex: 50 }}>
      <div className="max-w-[640px] rounded px-4 py-[14px] text-[14px] text-[var(--c-surface-bar)] bg-[var(--c-ink)] shadow-lg">{text}</div>
    </div>
  );
}

export function App() {
  const [account, setAccount] = useState<XtreamAccount | null>(loadAccount);
  const [client, setClient] = useState<XtreamClient | null>(() => makeClient(loadAccount()));
  const [settings, setSettingsState] = useState<Settings>(loadSettings);
  // Modo noite: aplica já e volta a ver a cada minuto (o automático muda às 19h e às 7h).
  useEffect(() => {
    const check = () => applyNight(isNight(settings.night));
    check();
    const t = setInterval(check, 60000);
    return () => clearInterval(t);
  }, [settings.night]);
  const [privateMode, setPrivateMode] = useState(false);
  const parental = useMemo(() => new ParentalControl(), []);
  const profiles = useMemo(() => new ProfileStore(), []);
  const [, setTick] = useState(0);
  useEffect(() => {
    const bump = () => setTick((t) => t + 1);
    const a = parental.subscribe(bump);
    const b = profiles.subscribe(bump);
    const c = onLangChange(bump);
    document.documentElement.lang = lang();
    return () => {
      a();
      b();
      c();
    };
  }, []);
  const profile = profiles.active;
  const [stack, setStack] = useState<Route[]>(() => (profiles.shouldAsk ? [{ name: 'home' }, { name: 'profiles' }] : [{ name: 'home' }]));
  const [toastText, setToastText] = useState('');
  const [dialog, setDialog] = useState<
    { kind: 'ready'; build: number; version: string; releases: Release[] } | { kind: 'news'; releases: Release[] } | null
  >(null);
  const toastTimer = useRef<ReturnType<typeof setTimeout>>();
  const library = useMemo(() => (client ? new ChannelLibrary(profiles.scoped(client.accountKey)) : null), [client, profile.id]);
  const progress = useMemo(() => (client ? new WatchProgress(profiles.scoped(client.accountKey)) : null), [client, profile.id]);

  useEffect(() => video.setEngine(settings.engine), [settings.engine]);

  // Lembretes do Guia: vê a cada 20 s. No leitor só avisa (não rouba as teclas).
  const [alert, setAlert] = useState<{ r: Reminder; back: string } | null>(null);
  const live = useRef({ stack, client });
  live.current = { stack, client };
  useEffect(() => {
    const tick = () => {
      const { stack: st, client: cl } = live.current;
      if (!cl) return;
      const due = reminders.takeDue(Date.now()).filter((r) => r.account === cl.accountKey);
      const r = due[0];
      if (!r) return;
      const top = st[st.length - 1]?.name;
      if (top === 'player' || top === 'vod') {
        setToastText(tr('Lembrete: {0} começa agora em {1}.', r.title, r.channel.name));
        clearTimeout(toastTimer.current);
        toastTimer.current = setTimeout(() => setToastText(''), 12000);
      } else setAlert({ r, back: getCurrentFocusKey() });
    };
    const t = setInterval(tick, 20000);
    const first = setTimeout(tick, 3000);
    return () => {
      clearInterval(t);
      clearTimeout(first);
    };
  }, []);

  const toast = useCallback((text: string) => {
    setToastText(text);
    clearTimeout(toastTimer.current);
    toastTimer.current = setTimeout(() => setToastText(''), 3500);
  }, []);

  // Atualização automática: avisa o carregador que a app abriu e diz quando
  // uma versão nova ficou pronta (entra na próxima vez que a app abrir).
  useEffect(() => {
    markBooted();
    const u = updater();
    if (!u) return;
    let told = false;
    return u.onChange(() => {
      const p = u.pending;
      if (u.status === 'ready' && p && !told) {
        told = true;
        if (postponed(p.build)) return;
        void pendingNotes(p.build).then((notes) => setDialog({ kind: 'ready', build: p.build, version: p.version, releases: [{ version: p.version, notes }] }));
      }
    });
  }, []);

  // Depois de atualizar: mostra as novidades (uma vez por versão).
  useEffect(() => {
    const seen = takeSeenVersion(__APP_VERSION__);
    if (!seen || !newer(__APP_VERSION__, seen)) return;
    const list = releasesSince(seen, __APP_VERSION__).slice(0, 3);
    if (list.length) setDialog({ kind: 'news', releases: list });
  }, []);

  // No primeiro ecrã, Voltar pergunta antes de fechar (pedido do utilizador);
  // a tecla Exit do comando continua a fechar logo (é do próprio Tizen).
  const [askExit, setAskExit] = useState(false);
  const back = useCallback(() => {
    setStack((s) => {
      if (s.length > 1) return s.slice(0, -1);
      setAskExit(true);
      return s;
    });
  }, []);

  const state: AppState = {
    account,
    client,
    library,
    progress,
    parental,
    profiles,
    profile,
    allowCategory: (cat) => !parental.hides(cat.id, cat.name) && (!profile.kids || categoryGenre(cat.name) === 'kids'),
    settings,
    privateMode,
    route: stack[stack.length - 1],
    // OK carregado duas vezes depressa abria o mesmo ecrã duas vezes (dois leitores
    // por cima um do outro; Voltar tinha de ser carregado duas vezes).
    push: (r) => setStack((s) => (s[s.length - 1]?.name === r.name && (r.name === 'player' || r.name === 'vod') ? s : [...s, r])),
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
      void clearLists();
      saveAccount(null);
      setAccount(null);
      setClient(null);
      setStack([{ name: 'home' }]);
    },
    toast,
  };

  // Mensagens do operador (ramo `operador`): lê ao abrir e a cada 6 h; cada uma
  // aparece uma vez, só no Início, nunca por cima de um vídeo.
  const [opQueue, setOpQueue] = useState<OperatorMessage[]>([]);
  useEffect(() => {
    const load = () =>
      void fetchOperator().then((c) => {
        const list = pendingMessages(c, Date.now(), seenMessages());
        if (belowMinimum(c, __APP_VERSION__))
          list.unshift({ id: `min:${c.minVersion}:${Date.now()}`, title: tr('Esta versão da app é antiga'), body: tr('O operador pede a versão {0} ou mais recente. A app atualiza-se sozinha pela internet; se não acontecer, peça ajuda ao suporte.', c.minVersion), warning: true, platforms: [] });
        setOpQueue((q) => [...q, ...list.filter((m) => !q.some((x) => x.id === m.id))]);
      });
    const first = setTimeout(load, 6000);
    const every = setInterval(load, 6 * 3600 * 1000);
    return () => {
      clearTimeout(first);
      clearInterval(every);
    };
  }, []);
  const opMessage = opQueue[0];
  const closeOp = () => {
    if (opMessage && !opMessage.id.startsWith('min:')) markSeen(opMessage.id);
    setOpQueue((q) => q.slice(1));
  };

  // Abrir no último canal (Definições > Leitor): uma vez por abertura, quando a
  // app chega ao Início com conta e perfil escolhidos. Nunca no perfil Crianças.
  // Fica Início > Canais > leitor, para Voltar dar a lista com a pré-visualização.
  const openedLast = useRef(false);
  useEffect(() => {
    if (openedLast.current || !client || !library || stack.length !== 1 || stack[0].name !== 'home') return;
    openedLast.current = true;
    const lastId = library.recents[0]?.id;
    if (!settings.openLast || profile.kids || !lastId) return;
    void loadLive(client)
      .then((d) => {
        const now = stRef.current;
        if (now.route.name !== 'home') return;
        const all = filterAllowed(now, d.channels, d.categories).items;
        const ch = all.find((c) => c.id === lastId);
        if (!ch) return;
        const list = all.filter((c) => c.categoryId === ch.categoryId);
        setStack((st) => (st.length === 1 ? [...st, { name: 'catalog', tab: 0 }, { name: 'player', channels: list, index: Math.max(0, list.indexOf(ch)) }] : st));
      })
      .catch(() => undefined);
  }, [client, library, stack]);

  // Guia XMLTV externo (de Definições ou da lista M3U), em segundo plano.
  useEffect(() => {
    if (!client) return;
    const t = setTimeout(() => {
      void loadGuide(client).catch((e) => logError('guia XMLTV', e instanceof Error ? e.message : String(e)));
    }, 4000);
    return () => clearTimeout(t);
  }, [client]);

  // Voltar: primeiro o ecrã (fechar painéis), depois a pilha de ecrãs.
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (keyOf(e) !== 'back') return;
      const t = e.target as HTMLElement | null;
      if (t && t.tagName === 'INPUT') return;
      e.preventDefault();
      // Com o mini-leitor no ecrã, Voltar fecha-o primeiro (sempre funciona).
      if (miniVod.get() && !['vod', 'player'].includes(live.current.stack[live.current.stack.length - 1]?.name ?? '')) {
        miniCloser.current();
        return;
      }
      if (!handleBack()) back();
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [back]);

  // Tecla Guia do comando: abre o Guia de TV de qualquer ecrã (no leitor em
  // direto já abre no canal que está a dar). Começa no último canal visto.
  const stRef = useRef(state);
  stRef.current = state;
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (keyOf(e) !== 'guide') return;
      const st = stRef.current;
      const c = st.client;
      if (!c || ['guide', 'player', 'login', 'vod'].includes(st.route.name)) return;
      e.preventDefault();
      void loadLive(c)
        .then((d) => {
          const now = stRef.current;
          if (now.route.name === 'guide') return;
          const list = filterAllowed(now, d.channels, d.categories).items;
          if (!list.length) return;
          const lastId = now.library?.recents[0]?.id;
          const i = Math.max(0, list.findIndex((ch) => ch.id === lastId));
          now.push({ name: 'guide', channels: list, index: i });
        })
        .catch(() => undefined);
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);

  // Mini-leitor de filmes/episódios (Voltar no ecrã inteiro).
  const [mini, setMini] = useState(miniVod.get());
  useEffect(() => miniVod.subscribe(setMini), []);
  useEffect(() => {
    if (!mini) return;
    // Se o leitor abrir outra coisa (canal, pré-visualização) ou parar, fecha.
    const off = video.subscribe((v) => {
      if (!v.active || v.url !== mini.url) miniVod.set(null);
    });
    video.listen({
      onFirstFrame: () => undefined,
      onBuffering: () => undefined,
      onError: (m) => {
        logError('mini-leitor', m);
        closeMini();
      },
      onEnded: () => {
        const it = mini.queue[mini.index];
        if (it) progress?.forget(it, !!mini.series);
        closeMini(false);
      },
    });
    const keep = setInterval(() => saveMini(mini), 10000);
    // Teclas do mini-leitor (antes dos ecrãs): ⏯/▶ volta ao ecrã inteiro, ■ fecha.
    const onKey = (e: KeyboardEvent) => {
      const k = keyOf(e);
      const top = live.current.stack[live.current.stack.length - 1]?.name;
      if (top === 'vod' || top === 'player') return;
      if (k === 'playPause' || k === 'play' || k === 'pause') {
        e.preventDefault();
        e.stopImmediatePropagation();
        saveMini(mini);
        setStack((st) => [...st, { name: 'vod', queue: mini.queue, index: mini.index, series: mini.series }]);
      } else if (k === 'stop') {
        e.preventDefault();
        e.stopImmediatePropagation();
        closeMini();
      }
    };
    window.addEventListener('keydown', onKey, true);
    return () => {
      off();
      clearInterval(keep);
      window.removeEventListener('keydown', onKey, true);
    };
  }, [mini]);
  function saveMini(m: MiniVod) {
    const it = m.queue[m.index];
    const t = video.time();
    if (it && !it.replay && t.duration) progress?.record(it, t.position, t.duration, m.series, privateMode);
  }
  function closeMini(save = true) {
    const m = miniVod.get();
    if (!m) return;
    if (save) saveMini(m);
    miniVod.set(null);
    video.stop();
  }
  const miniCloser = useRef(closeMini);
  miniCloser.current = closeMini;
  const miniShown = !!mini && state.route.name !== 'vod' && state.route.name !== 'player';

  const route = state.route;
  let screen: JSX.Element;
  if (route.name === 'login') screen = <Login fresh={route.fresh} />;
  else if (route.name === 'accounts') screen = <Accounts />;
  else if (route.name === 'sourceTest' && client) screen = <SourceTest />;
  else if (route.name === 'catalog' && client) screen = <Catalog key={client.accountKey + route.tab} tab={route.tab} search={route.search} />;
  else if (route.name === 'player' && client) screen = <LivePlayer key="player" channels={route.channels} start={route.index} />;
  else if (route.name === 'settings') screen = <SettingsScreen />;
  else if (route.name === 'search' && client) screen = <Search />;
  else if (route.name === 'profiles') screen = <Profiles />;
  else if (route.name === 'radio') screen = <Radio key="radio" play={route.play} />;
  else if (route.name === 'podcasts') screen = <Podcasts key="podcasts" resume={route.resume} />;
  else if (route.name === 'groups' && client) screen = <GroupsEditor />;
  else if (route.name === 'guide' && client) screen = <Guide key="guide" channels={route.channels} start={route.index} />;
  else if (route.name === 'details' && client) screen = <Details key={route.item.kind + route.item.id} item={route.item} />;
  else if (route.name === 'episodes' && client) screen = <Episodes key={route.series.id} series={route.series} />;
  else if (route.name === 'vod' && client) screen = <VodPlayer key={'vod:' + (route.queue[route.index]?.id ?? '')} queue={route.queue} start={route.index} series={route.series} />;
  else screen = <Home />;

  return (
    <AppContext.Provider value={state}>
      <Backdrop />
      {/* Camada própria acima do vídeo: sem isto, na Samsung o vídeo (plano de
          hardware) às vezes ficava por cima das opções e dos menus. */}
      <div className="absolute left-0 top-0 w-full h-full" style={{ zIndex: 1, transform: 'translateZ(0)', ...(miniShown ? holeStyle : null) }}>{screen}</div>
      {!miniShown && <SubtitleOverlay />}
      {(route.name === 'vod' || route.name === 'player') && <TranslateBadge />}
      {miniShown && mini && <MiniFrame mini={mini} />}
      <RestartOverlay />
      {/* Nunca por cima do vídeo em ecrã inteiro: espera que saia do leitor. */}
      {dialog && route.name !== 'player' && route.name !== 'vod' && (
        dialog.kind === 'ready' ? (
          <UpdateDialog
            title={tr('Nova versão {0}', dialog.version)}
            text={tr('Já está descarregada e verificada. Atualizar fecha e abre a app (2 segundos).')}
            releases={dialog.releases}
            primary={{ label: tr('Atualizar agora'), onPress: () => restartApp() }}
            secondary={{
              label: tr('Depois'),
              onPress: () => {
                postpone(dialog.build);
                setDialog(null);
                toast(tr('A versão nova entra na próxima vez que abrir a app.'));
              },
            }}
            onClose={() => setDialog(null)}
          />
        ) : (
          <UpdateDialog
            title={tr('Novidades da versão {0}', __APP_VERSION__)}
            text={tr('A app foi atualizada.')}
            releases={dialog.releases}
            primary={{ label: tr('OK'), onPress: () => setDialog(null) }}
            onClose={() => setDialog(null)}
          />
        )
      )}
      {askExit && (
        <ConfirmDialog
          spec={{
            icon: 'logout',
            title: tr('Sair da app?'),
            primary: { label: tr('Sair'), icon: 'logout', onPress: () => exitApp() },
            secondary: { label: tr('Ficar'), onPress: () => setAskExit(false) },
            focusSecondary: true,
          }}
          onClose={() => setAskExit(false)}
        />
      )}
      {opMessage && !dialog && !alert && route.name === 'home' && (
        <ConfirmDialog
          spec={{
            icon: opMessage.warning ? 'error_outline' : 'notifications_active',
            tone: opMessage.warning ? 'bad' : 'info',
            title: opMessage.title || tr('Mensagem do operador'),
            text: opMessage.body,
            primary: { label: tr('OK'), onPress: closeOp },
          }}
          onClose={closeOp}
        />
      )}
      {alert && (
        <ReminderAlert
          r={alert.r}
          onWatch={() => {
            const r = alert.r;
            setAlert(null);
            setStack((st) => [...st, { name: 'player', channels: [r.channel], index: 0 }]);
          }}
          onClose={() => {
            const back = alert.back;
            setAlert(null);
            setTimeout(() => back && doesFocusableExist(back) && setFocus(back), 0);
          }}
        />
      )}
      {toastText && <Toast text={toastText} />}
    </AppContext.Provider>
  );
}

// Buraco na camada dos ecrãs para o vídeo do mini-leitor se ver (o vídeo
// está por baixo de tudo; qualquer fundo opaco por cima taparia a imagem).
const holeStyle = (() => {
  const { x, y, w, h } = MINI;
  const p = `polygon(evenodd, 0 0, 1280px 0, 1280px 720px, 0 720px, 0 0, ${x}px ${y}px, ${x}px ${y + h}px, ${x + w}px ${y + h}px, ${x + w}px ${y}px, ${x}px ${y}px)`;
  return { clipPath: p, WebkitClipPath: p } as const;
})();

/** Moldura e nome à volta do mini-leitor, com as teclas. */
function MiniFrame({ mini }: { mini: MiniVod }) {
  const { x, y, w, h } = MINI;
  const it = mini.queue[mini.index];
  const name = it ? (mini.series ? episodeTitle(it.name, mini.series.name, it.episode || mini.index + 1) : it.name) : '';
  return (
    <div className="absolute pointer-events-none" style={{ left: x, top: y - 46, width: w, height: h + 46, zIndex: 30 }}>
      <div className="h-[40px] rounded-t-[10px] px-3 flex flex-col justify-center" style={{ background: 'var(--c-bg-87)' }}>
        <div className="text-[13.5px] font-semibold truncate">{name}</div>
        <div className="text-[13px] text-muted truncate">{tr('Voltar fecha · ⏯ ecrã inteiro')}</div>
      </div>
      <div className="absolute left-0 w-full rounded-b-[6px]" style={{ top: 40, height: h + 6, border: '2px solid var(--c-white-20)', borderTop: 'none' }} />
    </div>
  );
}

/** "A atualizar…" por cima de tudo; se a TV não recarregar, pede para reabrir. */
function RestartOverlay() {
  const [phase, setPhase] = useState<'restarting' | 'manual' | null>(null);
  useEffect(() => onRestartPhase(setPhase), []);
  useEffect(() => {
    if (!phase) return;
    // Bloqueia as teclas enquanto recarrega (menos Return/Exit no aviso final).
    const stop = (e: KeyboardEvent) => {
      if (phase === 'manual' && (e.keyCode === 10009 || e.keyCode === 10182 || e.keyCode === 27 || e.keyCode === 13)) {
        exitApp();
        return;
      }
      e.stopImmediatePropagation();
      e.preventDefault();
    };
    window.addEventListener('keydown', stop, true);
    return () => window.removeEventListener('keydown', stop, true);
  }, [phase]);
  if (!phase) return null;
  return (
    <div className="absolute left-0 top-0 w-full h-full flex flex-col items-center justify-center" style={{ background: 'var(--c-bg)', zIndex: 100 }}>
      {phase === 'restarting' ? (
        <>
          <div className="text-[28px] font-extrabold">{tr('A atualizar…')}</div>
          <div className="mt-3 text-[17px] text-muted">{tr('A app vai fechar e abrir sozinha.')}</div>
        </>
      ) : (
        <>
          <div className="text-[28px] font-extrabold">{tr('Atualização concluída')}</div>
          <div className="mt-3 text-[17px] text-muted">{tr('Esta TV não reabriu a app sozinha. Carregue em OK para fechar e volte a abri-la.')}</div>
        </>
      )}
    </div>
  );
}
