import { ChannelLogo } from '../ui/ChannelLogo';
import { KeyHints, type KeyCap } from '../ui/KeyHints';
import { useEffect, useMemo, useRef, useState } from 'react';
import { lowerVersion, pickVersion, tierOf, versionsOf } from '../core/quality';
import { logError } from '../core/errorLog';
import { pause, resume } from '@noriginmedia/norigin-spatial-navigation';
import { useApp, useLibraryVersion } from '../app/state';
import { cachedEpg, formatTime, nowAndNext, peekEpg, progressOf, type EpgProgram } from '../core/epg';
import type { Channel } from '../core/xtream';
import { useKeys } from '../keys';
import { liveReturn } from '../core/liveReturn';
import { liveFormat, wrapUrl } from '../platform/platform';
import { FULL, video } from '../player';
import { loadAspect } from '../core/aspectPrefs';
import { PlayerOptions, StatsOverlay } from '../ui/PlayerOptions';
import { Icon } from '../ui/Icon';
import { Spinner } from '../ui/Spinner';
import { ZapList } from '../ui/ZapList';
import { peekLive } from '../core/liveCache';
import { filterAllowed } from '../app/state';
import { buildZapGroups } from '../ui/zapGroups';
import { tr } from '../i18n';

// Leitor em direto (PlayerScreen.live da app Flutter): cima/baixo e CH±
// mudam de canal, esquerda volta ao canal anterior, OK mostra o mini-guia,
// números saltam para o canal, vermelho marca favorito.

/** Média sem os extremos quando há amostras suficientes. */
export function summarize(samples: number[]): { avg: number; best: number; worst: number } | null {
  if (!samples.length) return null;
  const sorted = samples.slice().sort((a, b) => a - b);
  const trimmed = sorted.length >= 5 ? sorted.slice(1, -1) : sorted;
  const avg = Math.round(trimmed.reduce((s, v) => s + v, 0) / trimmed.length);
  return { avg, best: sorted[0], worst: sorted[sorted.length - 1] };
}

function MiniGuide({ channel, number, programs, zap, rewind }: { channel: Channel; number: number; programs: EpgProgram[] | null; zap: string; rewind: boolean }) {
  const [now, next] = programs ? nowAndNext(programs, new Date()) : [null, null];
  const left = now ? Math.max(0, Math.round((now.end.getTime() - Date.now()) / 60000)) : 0;
  return (
    <div className="absolute left-6 top-6 w-[640px] rounded-[16px] px-6 py-5" style={{ background: 'var(--c-bg-94)', border: '1px solid var(--c-white-10)', boxShadow: '0 16px 40px -12px var(--c-black-60)' }}>
      <div className="flex items-center">
        <ChannelLogo url={channel.logo} name={channel.name} size={44} />
        <div className="ml-4 min-w-0 flex-1">
          <div className="flex items-baseline min-w-0">
            <span className="flex-none text-[20px] font-bold text-primary tabular">{number}</span>
            <span className="ml-3 text-[26px] font-extrabold leading-[1.15] ellipsis">{channel.name}</span>
          </div>
        </div>
      </div>
      {now ? (
        <>
          <div className="mt-3 flex items-baseline text-[18px]">
            <span className="flex-1 font-semibold ellipsis">{now.title}</span>
            <span className="ml-4 text-[14px] text-muted tabular flex-none">{tr('faltam {0} min', left)}</span>
          </div>
          <div className="mt-2 flex items-center">
            <span className="text-[14px] text-muted tabular">{formatTime(now.start)}</span>
            <div className="mx-3 flex-1 h-1 rounded-sm bg-[var(--c-white-20)]">
              <div className="h-1 rounded-sm bg-accent" style={{ width: `${Math.round(progressOf(now, new Date()) * 100)}%` }} />
            </div>
            <span className="text-[14px] text-muted tabular">{formatTime(now.end)}</span>
          </div>
          {next && (
            <div className="mt-2 text-[15px] text-muted ellipsis">
              <span className="tabular">{formatTime(next.start)}</span>
              <span className="ml-3">{next.title}</span>
            </div>
          )}
        </>
      ) : (
        programs && <div className="mt-3 text-[16px] text-muted">{tr('Guia indisponível para este canal')}</div>
      )}
      <KeyHints
        className="mt-3"
        items={[
          [['expand_less', 'expand_more'], tr('mudar de canal')],
          [['chevron_left'], tr('canal anterior')],
          [['chevron_right'], tr('áudio, legendas, imagem')],
          [[{ text: 'OK OK' }], tr('lista de canais')],
          ...(rewind ? ([[['fast_rewind'], tr('recuar no direto')]] as [KeyCap[], string][]) : []),
        ]}
      />
      {zap && <div className="mt-1 text-[13px] text-[var(--c-dim)]">{zap}</div>}
    </div>
  );
}

export function LivePlayer({ channels: initial, start }: { channels: Channel[]; start: number }) {
  useLibraryVersion();
  const app = useApp();
  const client = app.client!;
  // A lista onde se faz zapping; muda quando se escolhe outra categoria na lista (OK OK, esquerda).
  const [channels, setChannels] = useState(initial);
  const [current, setCurrent] = useState(start);
  const [view, setView] = useState('cur');
  const [previous, setPrevious] = useState<number | null>(null);
  const [guide, setGuide] = useState(true);
  const [buffering, setBuffering] = useState(true);
  const [error, setError] = useState('');
  const [programs, setPrograms] = useState<EpgProgram[] | null>(null);
  const [samples, setSamples] = useState<number[]>([]);
  const [lastZap, setLastZap] = useState<number | null>(null);
  const [digits, setDigits] = useState('');
  const [retry, setRetry] = useState(0);
  const [options, setOptions] = useState(false);
  const [list, setList] = useState(false);
  const [stats, setStats] = useState(false);
  // Versão mais leve deste canal, depois de a escolhida falhar (rede fraca).
  const [lower, setLower] = useState<Channel | null>(null);
  // Recuar no direto: minutos atrás do direto (0 = direto). Usa o arquivo do
  // servidor (timeshift), só em canais com "Ver de novo". [want] muda logo ao
  // carregar na tecla; [shift] só 0,9 s depois, para várias pressões abrirem uma vez.
  const [want, setWant] = useState(0);
  const [shift, setShift] = useState(0);
  const [livePaused, setLivePaused] = useState(false);
  const pausedAt = useRef(0);
  const offset = useRef(0);
  const zapStart = useRef(0);
  // Última tecla de troca de canal; outra em menos de 600 ms = rajada (ver tune()).
  const lastZapAt = useRef(0);
  const zapBurst = useRef(false);
  const lastOk = useRef(0);
  // Religar sozinho: esperas de 2, 5, 10 e 20 s; a contagem recomeça quando a imagem volta.
  const attempts = useRef(0);
  const [reconnectIn, setReconnectIn] = useState<number | null>(null);
  const stallTimer = useRef<ReturnType<typeof setTimeout>>();
  const guideTimer = useRef<ReturnType<typeof setTimeout>>();
  const digitTimer = useRef<ReturnType<typeof setTimeout>>();
  const channel = channels[current];
  const canShift = !!channel && channel.catchup && !client.account.m3u && /^\d+$/.test(channel.id);
  const maxShift = Math.min(240, channel?.archiveDays ? channel.archiveDays * 1440 : 120);

  const showGuide = (ms = 5000) => {
    setGuide(true);
    clearTimeout(guideTimer.current);
    guideTimer.current = setTimeout(() => setGuide(false), ms);
  };

  // Sem navegação por setas aqui (as teclas são do leitor), exceto no painel de opções.
  useEffect(() => {
    if (options) resume();
    else pause();
  }, [options]);
  useEffect(() => {
    return () => {
      resume();
      video.stop();
      clearTimeout(guideTimer.current);
      clearTimeout(digitTimer.current);
    };
  }, []);

  useEffect(() => {
    void client.serverOffset().then((o) => (offset.current = o));
  }, [client]);
  useEffect(() => {
    if (want === shift) return;
    const t = setTimeout(() => setShift(want), 900);
    return () => clearTimeout(t);
  }, [want, shift]);

  useEffect(() => {
    if (!channel) return;
    setError('');
    setBuffering(true);
    showGuide();
    app.library?.watched(channel, app.privateMode);
    liveReturn.id = channel.id;
    if (app.settings.lastChannel !== channel.id) app.setSettings({ ...app.settings, lastChannel: channel.id });
    const started = zapStart.current;
    const target = lower ?? pickVersion(channel, channels, app.settings.quality);
    const back = (msg: string) => {
      app.toast(msg);
      setWant(0);
      setShift(0);
    };
    const url =
      shift > 0
        ? client.catchupUrl(target, { title: '', description: '', start: new Date(Date.now() - shift * 60000), end: new Date(Date.now() + 60 * 60000) }, offset.current)
        : client.liveUrl(target, liveFormat(app.settings.format, attempts.current));
    const tune = () => {
    const reused = video.play(wrapUrl(url), FULL, {
      onEnded: () => {
        if (shift > 0) back(tr('De volta ao direto.'));
      },
      onFirstFrame: () => {
        setBuffering(false);
        clearTimeout(stallTimer.current);
        if (attempts.current) app.toast(tr('Canal religado.'));
        attempts.current = 0;
        if (!started) return;
        const ms = Math.round(performance.now() - started);
        zapStart.current = 0;
        setLastZap(ms);
        setSamples((s) => [...s.slice(-49), ms]);
      },
      onBuffering: (b) => {
        setBuffering(b);
        // Imagem parada há 15 s a carregar: trata como queda e religa.
        clearTimeout(stallTimer.current);
        if (b) stallTimer.current = setTimeout(() => stalled(), 15000);
      },
      onNotice: (m) => app.toast(m),
      onError: (m) => {
        clearTimeout(stallTimer.current);
        if (shift > 0) {
          logError(`recuar ${channel.name}`, m);
          return back(tr('Não deu para recuar neste canal. De volta ao direto.'));
        }
        zapStart.current = 0;
        logError(`canal ${channel.name}`, m);
        const next = app.settings.quality === 'auto' ? lowerVersion(target, channel, channels) : null;
        if (next) {
          app.toast(tr('Não abriu nesta qualidade. A tentar {0}.', next.name));
          setLower(next);
          return;
        }
        if (scheduleReconnect(m)) return;
        setError(m);
        setBuffering(false);
        setGuide(true);
      },
    }, { latency: app.settings.latency });
    video.setAspect(loadAspect(`live:${channel.id}`));
    setLivePaused(false);
    if (reused) setBuffering(false);
    // Sem imagem 20 s depois de abrir (servidor calado, sem erro): religa.
    else stallTimer.current = setTimeout(() => stalled(), 20000);
    };
    // Várias teclas de canal seguidas (cima/baixo, números): o nome e o guia mudam logo,
    // mas só abre o canal onde o cursor parar. Cada abertura do AVPlay prende a TV;
    // abrir todos os canais de passagem atrasava o último (e o servidor recusava ligações).
    const burst = zapBurst.current;
    zapBurst.current = false;
    const tuneTimer = burst ? setTimeout(tune, 450) : undefined;
    if (!burst) tune();
    setPrograms(null);
    let alive = true;
    void cachedEpg(channel.id, () => client.shortEpg(channel)).then((p) => alive && setPrograms(p));
    return () => {
      alive = false;
      clearTimeout(tuneTimer);
      clearTimeout(stallTimer.current);
    };
  }, [channel?.id, retry, lower, shift]);

  // Contagem até à próxima tentativa.
  useEffect(() => {
    if (reconnectIn === null) return;
    if (reconnectIn <= 0) {
      setReconnectIn(null);
      video.stop();
      setRetry((r) => r + 1);
      return;
    }
    const t = setTimeout(() => setReconnectIn((n) => (n === null ? null : n - 1)), 1000);
    return () => clearTimeout(t);
  }, [reconnectIn]);

  // Sem imagem há muito tempo: nova tentativa ou, esgotadas, o cartão de erro
  // (antes ficava a rodar o círculo para sempre).
  function stalled() {
    const m = tr('O canal parou de responder.');
    if (scheduleReconnect(m)) return;
    setError(m);
    setBuffering(false);
    setGuide(true);
  }

  /** Marca uma nova tentativa; false quando já se tentou 4 vezes (mostra o erro). */
  function scheduleReconnect(message: string): boolean {
    const waits = [2, 5, 10, 20];
    const n = attempts.current;
    if (n >= waits.length) return false;
    attempts.current = n + 1;
    logError(`canal ${channels[current]?.name ?? ''}`, `${message} (religar ${n + 1}/${waits.length})`);
    setBuffering(true);
    setReconnectIn(waits[n]);
    return true;
  }

  const goTo = (i: number) => {
    if (i === current || i < 0 || i >= channels.length) return;
    const t = performance.now();
    zapBurst.current = t - lastZapAt.current < 600;
    lastZapAt.current = t;
    zapStart.current = t;
    attempts.current = 0;
    setReconnectIn(null);
    setLower(null);
    setWant(0);
    setShift(0);
    setPrevious(current);
    setCurrent(i);
  };
  const zap = (delta: number) => goTo((current + delta + channels.length) % channels.length);

  useKeys((key) => {
    if (key === 'back') return false; // tratado pela app (volta à lista)
    if (key === 'tools') return setOptions(true);
    // CH+ vai para o canal seguinte (número maior), como num televisor; as
    // setas seguem a lista (cima = canal acima na lista).
    if (key === 'chUp' || key === 'down') return zap(1);
    if (key === 'chDown' || key === 'up') return zap(-1);
    // Recuar no direto (como na app PC/Android): ⏪ recua 5 min, ⏩ avança, ⏸ pausa.
    if (key === 'rew') {
      if (!canShift) return app.toast(tr('Este canal não deixa recuar (o servidor não guarda o arquivo dele).'));
      return setWant((w) => Math.min(maxShift, w + 5));
    }
    if (key === 'ff') {
      if (want <= 0) return app.toast(tr('Já está no direto.'));
      const n = Math.max(0, want - 5);
      if (!n) app.toast(tr('De volta ao direto.'));
      return setWant(n);
    }
    if (key === 'pause' || key === 'playPause' || (key === 'play' && livePaused)) {
      if (!livePaused) {
        if (key === 'play') return;
        video.pause();
        pausedAt.current = Date.now();
        setLivePaused(true);
        return showGuide(4000);
      }
      setLivePaused(false);
      const behind = Math.floor((Date.now() - pausedAt.current) / 60000);
      // Pausa curta ou canal sem arquivo: continua de onde estava.
      if (!canShift || behind < 1) return video.resume();
      return setWant((w) => Math.min(maxShift, w + behind));
    }
    if (key === 'left') return previous !== null ? goTo(previous) : showGuide();
    if (key === 'ok') {
      if (error || reconnectIn !== null) {
        zapStart.current = performance.now();
        attempts.current = 0;
        setReconnectIn(null);
        setError('');
        video.stop();
        return setRetry((r) => r + 1);
      }
      // OK duas vezes seguidas = lista de canais por cima do vídeo (como o Max
      // Player): troca de canal sem sair do ecrã inteiro. Para voltar à lista
      // com a pré-visualização continua a ser Voltar.
      const now = performance.now();
      if (key === 'ok' && now - lastOk.current < 700) {
        lastOk.current = 0;
        clearTimeout(guideTimer.current);
        setGuide(false);
        return setList(true);
      }
      if (key === 'ok') lastOk.current = now;
      if (guide) {
        clearTimeout(guideTimer.current);
        return setGuide(false);
      }
      return showGuide(8000);
    }
    if (key === 'guide') return app.replace({ name: 'guide', channels, index: current });
    if (key === 'info') return showGuide(8000);
    // Seta direita = painel de opções (como na app Android TV).
    if (key === 'right') {
      setGuide(false);
      return setOptions(true);
    }
    if (key === 'red') {
      if (!app.library || !channel) return;
      const on = app.library.toggleFavorite(channel);
      return app.toast(on ? tr('{0} adicionado aos favoritos.', channel.name) : tr('{0} removido dos favoritos.', channel.name));
    }
    if (key.startsWith('digit')) {
      const next = (digits + key.slice(5)).slice(-4);
      setDigits(next);
      clearTimeout(digitTimer.current);
      digitTimer.current = setTimeout(() => {
        setDigits('');
        const n = Number(next);
        const i = channels.findIndex((c, k) => (c.num || k + 1) === n);
        if (i >= 0) goTo(i);
        else app.toast(tr('Canal {0} não existe nesta lista.', n));
      }, 1500);
      return;
    }
    return false;
  }, !options && !list);

  // Países e categorias (como no catálogo): a lista atual, favoritos e, por
  // país, as categorias de canais permitidas a este perfil.
  const groupData = useMemo(() => {
    if (!list) return null;
    const live = peekLive(client);
    if (!live) return null;
    const allowed = filterAllowed(app, live.channels, live.categories);
    const byId = new Map(allowed.items.map((c) => [c.id, c] as const));
    const favs = (app.library?.favorites ?? []).map((r) => byId.get(r.id)).filter((c): c is Channel => !!c);
    return buildZapGroups(allowed.items, allowed.categories, [
      { id: 'cur', title: tr('Lista atual'), items: initial },
      { id: 'fav', title: tr('Favoritos'), items: favs },
    ]);
  }, [list, client, initial]);
  const shown = (view !== 'cur' && groupData?.lists.get(view)) || (view === 'cur' ? initial : channels);
  const shownCurrent = channel ? shown.findIndex((c) => c.id === channel.id) : -1;

  // Itens da lista por cima do vídeo (só quando abre; o "agora" vem do guia já em memória).
  const zapItems = useMemo(() => {
    if (!list) return [];
    const at = new Date();
    return shown.map((c, k) => {
      const p = peekEpg(c.id);
      return { id: c.id, title: c.name, logo: c.logo, num: c.num || k + 1, subtitle: p ? nowAndNext(p, at)[0]?.title : undefined };
    });
  }, [list, shown]);

  const sum = summarize(samples);
  const zapText =
    lastZap !== null
      ? `Zapping ${lastZap} ms${sum && samples.length > 1 ? ` · ${tr('média')} ${sum.avg} ms (${samples.length})` : ''} · ${video.state.engine} · ${app.settings.format.toUpperCase()}`
      : '';

  return (
    <div className="w-full h-full relative">
      {stats && <StatsOverlay />}
      {options && channel && (
        <PlayerOptions
          aspectKey={`live:${channel.id}`}
          favorite={app.library ? { on: app.library.isFavorite(channel.id), toggle: () => app.library?.toggleFavorite(channel) } : undefined}
          versions={(() => {
            const playing = lower ?? pickVersion(channel, channels, app.settings.quality);
            return versionsOf(channel, channels).map((v) => ({ id: v.id, label: tierOf(v.name) ? `${tierOf(v.name)} · ${v.name}` : v.name, selected: v.id === playing.id }));
          })()}
          onVersion={(id) => {
            const v = versionsOf(channel, channels).find((x) => x.id === id);
            if (!v) return;
            setOptions(false);
            zapStart.current = performance.now();
            video.stop();
            setLower(v);
            setRetry((r) => r + 1);
          }}
          statsOn={stats}
          onStats={setStats}
          onClose={() => setOptions(false)}
        />
      )}
      {list && (
        <ZapList
          title={(() => { const g = groupData?.groups.find((x) => x.id === view); return g?.full ?? g?.title ?? tr('Canais'); })()}
          items={zapItems}
          current={shownCurrent}
          groups={groupData?.groups}
          group={view}
          onGroup={setView}
          onPick={(i) => {
            setList(false);
            if (shown !== channels) {
              // Outra categoria: passa a fazer zapping nela.
              zapStart.current = performance.now();
              attempts.current = 0;
              setReconnectIn(null);
              setLower(null);
              setWant(0);
              setShift(0);
              setPrevious(null);
              setChannels(shown);
              setCurrent(i);
            } else goTo(i);
            showGuide();
          }}
          onClose={() => setList(false)}
        />
      )}
      {guide && channel && <MiniGuide channel={channel} number={channel.num || current + 1} programs={programs} zap={zapText} rewind={canShift} />}
      {(want > 0 || livePaused) && (
        <div className="absolute right-8 top-8 rounded-xl px-4 py-2 flex items-center text-[17px] font-semibold" style={{ background: 'var(--c-bg-87)', border: '1px solid var(--c-white-13)' }}>
          <Icon name={livePaused ? 'pause' : 'fast_rewind'} size={22} style={{ color: 'var(--c-accent)' }} />
          <span className="ml-2 tabular">{livePaused ? tr('Direto em pausa') : tr('{0} min atrás do direto', want)}</span>
          {want > 0 && <span className="ml-3 text-[14px] text-muted font-normal">{tr('⏩ avança · ao fim volta ao direto')}</span>}
        </div>
      )}
      {digits && <div className="absolute right-10 top-8 rounded-2xl bg-[var(--c-bg-87)] px-7 py-4 text-[48px] font-bold text-accent" style={{ border: '1px solid var(--c-primary)' }}>{digits}</div>}
      {(buffering || reconnectIn !== null) && !error && (
        <div className="absolute left-0 top-0 w-full h-full flex flex-col items-center justify-center pointer-events-none">
          <Spinner size={56} />
          {reconnectIn !== null && (
            <div className="mt-4 rounded-xl px-4 py-2 text-[15px]" style={{ background: 'var(--c-bg-85)' }}>
              {tr('Ligação perdida. A religar em {0} s ({1} de 4) · OK religa já', reconnectIn, attempts.current)}
            </div>
          )}
        </div>
      )}
      {error && (
        <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center">
          <div className="w-[520px] rounded-[14px] bg-surface p-6" style={{ border: '1px solid var(--c-white-13)' }}>
            <Icon name="error_outline" size={32} style={{ color: 'var(--c-danger)' }} />
            <div className="mt-3 text-[20px] font-bold">{tr('Este canal não abriu')}</div>
            <div className="mt-2 text-[15px] text-muted">{error}</div>
            <div className="mt-4 text-[14px]">{tr('OK tenta de novo · cima/baixo muda de canal · Voltar sai · em Definições pode trocar TS/HLS')}</div>
          </div>
        </div>
      )}
    </div>
  );
}
