import { ChannelLogo } from '../ui/ChannelLogo';
import { KeyHints } from '../ui/KeyHints';
import { useEffect, useRef, useState } from 'react';
import { lowerVersion, pickVersion } from '../core/quality';
import { logError } from '../core/errorLog';
import { pause, resume } from '@noriginmedia/norigin-spatial-navigation';
import { useApp, useLibraryVersion } from '../app/state';
import { cachedEpg, formatTime, nowAndNext, progressOf, type EpgProgram } from '../core/epg';
import type { Channel } from '../core/xtream';
import { useKeys } from '../keys';
import { wrapUrl } from '../platform/platform';
import { FULL, video } from '../player';
import { loadAspect } from '../core/aspectPrefs';
import { PlayerOptions, StatsOverlay } from '../ui/PlayerOptions';
import { Icon } from '../ui/Icon';
import { Spinner } from '../ui/Spinner';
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

function MiniGuide({ channel, number, programs, zap }: { channel: Channel; number: number; programs: EpgProgram[] | null; zap: string }) {
  const [now, next] = programs ? nowAndNext(programs, new Date()) : [null, null];
  const left = now ? Math.max(0, Math.round((now.end.getTime() - Date.now()) / 60000)) : 0;
  return (
    <div className="absolute left-6 top-6 w-[600px] rounded-[14px] px-5 py-4" style={{ background: 'var(--c-bg-87)', border: '1px solid var(--c-white-10)' }}>
      <div className="flex items-center">
        <ChannelLogo url={channel.logo} name={channel.name} size={44} />
        <div className="ml-4 min-w-0 flex-1">
          <div className="text-[13px] text-muted tabular">{number}</div>
          <div className="text-[24px] font-extrabold leading-[1.1] ellipsis">{channel.name}</div>
        </div>
      </div>
      {now ? (
        <>
          <div className="mt-3 flex items-baseline text-[18px]">
            <span className="flex-1 font-semibold ellipsis">{now.title}</span>
            <span className="ml-4 text-[14px] text-muted tabular flex-none">{tr('faltam {0} min', left)}</span>
          </div>
          <div className="mt-2 flex items-center">
            <span className="text-[13px] text-muted tabular">{formatTime(now.start)}</span>
            <div className="mx-3 flex-1 h-1 rounded-sm bg-[var(--c-white-20)]">
              <div className="h-1 rounded-sm bg-accent" style={{ width: `${Math.round(progressOf(now, new Date()) * 100)}%` }} />
            </div>
            <span className="text-[13px] text-muted tabular">{formatTime(now.end)}</span>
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
        ]}
      />
      {zap && <div className="mt-1 text-[12px] text-[var(--c-dim)]">{zap}</div>}
    </div>
  );
}

export function LivePlayer({ channels, start }: { channels: Channel[]; start: number }) {
  useLibraryVersion();
  const app = useApp();
  const client = app.client!;
  const [current, setCurrent] = useState(start);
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
  const [stats, setStats] = useState(false);
  // Versão mais leve deste canal, depois de a escolhida falhar (rede fraca).
  const [lower, setLower] = useState<Channel | null>(null);
  const zapStart = useRef(0);
  const guideTimer = useRef<ReturnType<typeof setTimeout>>();
  const digitTimer = useRef<ReturnType<typeof setTimeout>>();
  const channel = channels[current];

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
    if (!channel) return;
    setError('');
    setBuffering(true);
    showGuide();
    app.library?.watched(channel, app.privateMode);
    if (app.settings.lastChannel !== channel.id) app.setSettings({ ...app.settings, lastChannel: channel.id });
    const started = zapStart.current;
    const target = lower ?? pickVersion(channel, channels, app.settings.quality);
    const reused = video.play(wrapUrl(client.liveUrl(target, app.settings.format)), FULL, {
      onFirstFrame: () => {
        setBuffering(false);
        if (!started) return;
        const ms = Math.round(performance.now() - started);
        zapStart.current = 0;
        setLastZap(ms);
        setSamples((s) => [...s.slice(-49), ms]);
      },
      onBuffering: setBuffering,
      onNotice: (m) => app.toast(m),
      onError: (m) => {
        zapStart.current = 0;
        logError(`canal ${channel.name}`, m);
        const next = app.settings.quality === 'auto' ? lowerVersion(target, channel, channels) : null;
        if (next) {
          app.toast(tr('Não abriu nesta qualidade. A tentar {0}.', next.name));
          setLower(next);
          return;
        }
        setError(m);
        setBuffering(false);
        setGuide(true);
      },
    }, { latency: app.settings.latency });
    video.setAspect(loadAspect(`live:${channel.id}`));
    if (reused) setBuffering(false);
    setPrograms(null);
    let alive = true;
    void cachedEpg(channel.id, () => client.shortEpg(channel)).then((p) => alive && setPrograms(p));
    return () => {
      alive = false;
    };
  }, [current, retry, lower]);

  const goTo = (i: number) => {
    if (i === current || i < 0 || i >= channels.length) return;
    zapStart.current = performance.now();
    setLower(null);
    setPrevious(current);
    setCurrent(i);
  };
  const zap = (delta: number) => goTo((current + delta + channels.length) % channels.length);

  useKeys((key) => {
    if (key === 'back') return false; // tratado pela app (volta à lista)
    if (key === 'tools') return setOptions(true);
    if (key === 'chUp' || key === 'up') return zap(-1);
    if (key === 'chDown' || key === 'down') return zap(1);
    if (key === 'left') return previous !== null ? goTo(previous) : showGuide();
    if (key === 'ok' || key === 'playPause') {
      if (error) {
        zapStart.current = performance.now();
        video.stop();
        return setRetry((r) => r + 1);
      }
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
  }, !options);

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
          statsOn={stats}
          onStats={setStats}
          onClose={() => setOptions(false)}
        />
      )}
      {guide && channel && <MiniGuide channel={channel} number={channel.num || current + 1} programs={programs} zap={zapText} />}
      {digits && <div className="absolute right-10 top-8 rounded-2xl bg-[var(--c-bg-87)] px-7 py-4 text-[48px] font-bold text-accent" style={{ border: '1px solid var(--c-primary)' }}>{digits}</div>}
      {buffering && !error && (
        <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center pointer-events-none">
          <Spinner size={56} />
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
