import { KeyHints, type KeyCap } from '../ui/KeyHints';
import { useEffect, useRef, useState } from 'react';
import { logError } from '../core/errorLog';
import { pause as pauseNav, resume as resumeNav } from '@noriginmedia/norigin-spatial-navigation';
import { useApp } from '../app/state';
import type { VodItem } from '../core/xtream';
import { useKeys } from '../keys';
import { wrapUrl } from '../platform/platform';
import { FULL, video } from '../player';
import { loadAspect } from '../core/aspectPrefs';
import { PlayerOptions, StatsOverlay } from '../ui/PlayerOptions';
import { Icon } from '../ui/Icon';
import { Spinner } from '../ui/Spinner';
import { tr } from '../i18n';

// Leitor de filmes e episódios: OK pausa/continua, esquerda/direita andam
// 10 s (carregar várias vezes soma), CH± muda de episódio, guarda onde ficou.

export function clock(ms: number): string {
  const t = Math.max(0, Math.floor(ms / 1000));
  const h = Math.floor(t / 3600);
  const m = Math.floor((t % 3600) / 60);
  const s = t % 60;
  const mm = h ? String(m).padStart(2, '0') : String(m);
  return `${h ? h + ':' : ''}${mm}:${String(s).padStart(2, '0')}`;
}

export function VodPlayer({ queue, start, series }: { queue: VodItem[]; start: number; series?: VodItem }) {
  const app = useApp();
  const client = app.client!;
  const [index, setIndex] = useState(start);
  const [paused, setPaused] = useState(false);
  const [osd, setOsd] = useState(true);
  const [buffering, setBuffering] = useState(true);
  const [error, setError] = useState('');
  const [time, setTime] = useState({ position: 0, duration: 0 });
  const [seekTo, setSeekTo] = useState<number | null>(null);
  const [options, setOptions] = useState(false);
  const [stats, setStats] = useState(false);
  const osdTimer = useRef<ReturnType<typeof setTimeout>>();
  const seekTimer = useRef<ReturnType<typeof setTimeout>>();
  const item = queue[index];
  const st = useRef({ item, index });
  st.current = { item, index };

  const showOsd = (ms = 4000) => {
    setOsd(true);
    clearTimeout(osdTimer.current);
    osdTimer.current = setTimeout(() => setOsd(false), ms);
  };

  const save = () => {
    const t = video.time();
    const it = st.current.item;
    if (it && !it.replay && t.duration) app.progress?.record(it, t.position, t.duration, series, app.privateMode);
  };

  // Setas do leitor; o painel de opções usa a navegação normal.
  useEffect(() => {
    if (options) resumeNav();
    else pauseNav();
  }, [options]);

  useEffect(() => {
    const poll = setInterval(() => setTime(video.time()), 500);
    const keep = setInterval(save, 10000);
    return () => {
      save();
      clearInterval(poll);
      clearInterval(keep);
      clearTimeout(osdTimer.current);
      clearTimeout(seekTimer.current);
      video.stop();
      resumeNav();
    };
  }, []);

  useEffect(() => {
    if (!item) return;
    setError('');
    setBuffering(true);
    setPaused(false);
    setSeekTo(null);
    showOsd(5000);
    let url: string;
    try {
      url = wrapUrl(item.url ?? client.vodUrl(item));
    } catch (e) {
      setError(e instanceof Error ? e.message : tr('Conteúdo inválido.'));
      setBuffering(false);
      return;
    }
    const startAt = item.replay ? 0 : app.progress?.resumeAt(item, !!series) ?? 0;
    if (startAt) app.toast(tr('A continuar em {0}.', clock(startAt)));
    video.play(
      url,
      FULL,
      {
        onFirstFrame: () => setBuffering(false),
        onBuffering: setBuffering,
        onError: (m) => {
        logError(`vídeo ${item.name}`, m);
          setError(m);
          setBuffering(false);
          setOsd(true);
        },
        onEnded: () => {
          const { item: it, index: i } = st.current;
          app.progress?.forget(it, !!series);
          if (i + 1 < queue.length) setIndex(i + 1);
          else app.back();
        },
      },
      { startAt },
    );
    video.setAspect(loadAspect('vod'));
  }, [index]);

  const go = (i: number) => {
    if (i < 0 || i >= queue.length || i === index) return;
    save();
    setIndex(i);
  };

  const togglePause = () => {
    if (paused) video.resume();
    else video.pause();
    setPaused(!paused);
    showOsd(paused ? 3000 : 600000);
  };

  // Vários toques seguidos somam; o salto só acontece quando param.
  const seekBy = (delta: number) => {
    const base = seekTo ?? video.time().position;
    const dur = time.duration || video.time().duration;
    const target = Math.max(0, dur ? Math.min(dur - 2000, base + delta) : base + delta);
    setSeekTo(target);
    showOsd();
    clearTimeout(seekTimer.current);
    seekTimer.current = setTimeout(() => {
      video.seek(target);
      setSeekTo(null);
    }, 700);
  };

  useKeys((key) => {
    if (key === 'back') return false;
    // Seta baixo ou Tools = painel de opções (áudio, legendas, proporção…).
    if (key === 'down' || key === 'tools') {
      setOsd(false);
      return setOptions(true);
    }
    if (key === 'ok' || key === 'playPause') {
      if (error) {
        video.stop();
        const i = index;
        setIndex(-1);
        setTimeout(() => setIndex(i), 0);
        return;
      }
      return togglePause();
    }
    if (key === 'play') return paused && togglePause();
    if (key === 'pause') return !paused && togglePause();
    if (key === 'right') return seekBy(10000);
    if (key === 'left') return seekBy(-10000);
    if (key === 'chDown') return go(index + 1);
    if (key === 'chUp') return go(index - 1);
    if (key === 'up' || key === 'info') return showOsd(5000);
    return false;
  }, !options);

  const pos = seekTo ?? time.position;
  const frac = time.duration ? Math.min(1, pos / time.duration) : 0;
  const hasNext = index + 1 < queue.length;

  return (
    <div className="w-full h-full relative">
      {buffering && !error && (
        <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center pointer-events-none">
          <Spinner size={56} />
        </div>
      )}
      {stats && <StatsOverlay />}
      {options && <PlayerOptions aspectKey="vod" title={item?.name ?? ''} statsOn={stats} onStats={setStats} onClose={() => setOptions(false)} />}
      {paused && !osd && (
        <div className="absolute right-8 top-8 rounded-full p-3" style={{ background: 'var(--c-bg-70)' }}>
          <Icon name="pause" size={32} />
        </div>
      )}
      {error && (
        <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center">
          <div className="w-[520px] rounded-[14px] bg-surface p-6" style={{ border: '1px solid var(--c-white-13)' }}>
            <Icon name="error_outline" size={32} style={{ color: 'var(--c-danger)' }} />
            <div className="mt-3 text-[20px] font-bold">{tr('Este vídeo não abriu')}</div>
            <div className="mt-2 text-[15px] text-muted">{error}</div>
            <div className="mt-4 text-[14px]">{tr('OK tenta de novo · Voltar sai · em Definições pode experimentar o outro motor de vídeo')}</div>
          </div>
        </div>
      )}
      {osd && item && (
        <div className="absolute left-0 bottom-0 w-full px-12 pb-10 pt-24" style={{ background: 'linear-gradient(var(--c-bg-00), var(--c-bg-92))' }}>
          {series && <div className="text-[16px] font-semibold text-muted">{series.name}</div>}
          <div className="mt-1 flex items-center">
            <Icon name={paused ? 'play_arrow' : 'pause'} size={36} />
            <span className="ml-3 text-[26px] font-bold ellipsis">{item.name}</span>
          </div>
          <div className="mt-4 flex items-center">
            <span className="w-[72px] text-[15px] text-muted">{clock(pos)}</span>
            <div className="flex-1 h-[6px] rounded bg-[var(--c-white-25)]">
              <div className="h-[6px] rounded bg-accent" style={{ width: `${Math.round(frac * 100)}%` }} />
            </div>
            <span className="w-[72px] text-right text-[15px] text-muted">{time.duration ? clock(time.duration) : '--:--'}</span>
          </div>
          <KeyHints
            className="mt-3"
            items={[
              [[{ text: 'OK' }], tr('pausa')],
              [['chevron_left', 'chevron_right'], tr('10 s')],
              [['expand_more'], tr('opções')],
              ...(queue.length > 1 ? [[[{ text: 'CH±' }], hasNext ? tr('a seguir: {0}', queue[index + 1].name) : tr('episódio')] as [KeyCap[], string]] : []),
            ]}
          />
        </div>
      )}
    </div>
  );
}
