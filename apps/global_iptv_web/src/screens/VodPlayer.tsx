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
import { episodeTitle } from '../core/episodeTitle';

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

/** Hora do relógio a que acaba, daqui a `ms`. */
function endsAt(ms: number): string {
  const d = new Date(Date.now() + Math.max(0, ms));
  return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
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
  const [upNext, setUpNext] = useState<number | null>(null);
  const dismissed = useRef(-1);
  const retried = useRef(-1);
  const resumeFrom = useRef(0);
  const streak = useRef({ n: 0, at: 0, dir: 0 });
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
    const poll = setInterval(() => {
      const t = video.time();
      setTime(t);
      // Últimos 30 s de um episódio com outro a seguir: cartão "Próximo episódio".
      const { index: i } = st.current;
      if (series && i + 1 < queue.length && t.duration > 60000 && t.duration - t.position < 30000 && dismissed.current !== i) {
        setUpNext((u) => (u === null ? 10 : u));
      }
    }, 500);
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
    setUpNext(null);
    showOsd(5000);
    let url: string;
    try {
      url = wrapUrl(item.url ?? client.vodUrl(item));
    } catch (e) {
      setError(e instanceof Error ? e.message : tr('Conteúdo inválido.'));
      setBuffering(false);
      return;
    }
    const again = resumeFrom.current;
    resumeFrom.current = 0;
    const startAt = again || (item.replay ? 0 : app.progress?.resumeAt(item, !!series) ?? 0);
    if (startAt && !again) app.toast(tr('A continuar em {0}.', clock(startAt)));
    video.play(
      url,
      FULL,
      {
        onFirstFrame: () => setBuffering(false),
        onBuffering: setBuffering,
        onNotice: (m) => app.toast(m),
        onError: (m) => {
          logError(`vídeo ${item.name}`, m);
          // 1.ª falha: tenta outra vez sozinho a partir de onde estava.
          const { index: i } = st.current;
          if (retried.current !== i) {
            retried.current = i;
            const at = video.time().position;
            app.toast(tr('A ligação falhou. A tentar outra vez…'));
            restart(at);
            return;
          }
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

  // Volta a abrir o mesmo vídeo (opcionalmente a partir de uma posição).
  function restart(at = 0) {
    video.stop();
    resumeFrom.current = at > 5000 ? at : 0;
    const i = st.current.index;
    setIndex(-1);
    setTimeout(() => setIndex(i), 0);
  }

  // Contagem do cartão "Próximo episódio".
  useEffect(() => {
    if (upNext === null) return;
    if (upNext <= 0) {
      setUpNext(null);
      go(st.current.index + 1);
      return;
    }
    const t = setTimeout(() => setUpNext((u) => (u === null ? null : u - 1)), 1000);
    return () => clearTimeout(t);
  }, [upNext]);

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
    if (key === 'back') {
      if (upNext !== null) {
        dismissed.current = index;
        setUpNext(null);
        return true;
      }
      return false;
    }
    // Seta baixo ou Tools = painel de opções (áudio, legendas, proporção…).
    if (key === 'down' || key === 'tools') {
      setOsd(false);
      return setOptions(true);
    }
    if (key === 'ok' || key === 'playPause') {
      if (upNext !== null) {
        setUpNext(null);
        return go(index + 1);
      }
      if (error) {
        setError('');
        return restart(time.position);
      }
      return togglePause();
    }
    if (key === 'play') return paused && togglePause();
    if (key === 'pause') return !paused && togglePause();
    if (key === 'right' || key === 'left' || key === 'ff' || key === 'rew') {
      // Toques seguidos no mesmo sentido aceleram: 10 s, depois 30 s, depois 1 min.
      const dir = key === 'right' || key === 'ff' ? 1 : -1;
      const now = Date.now();
      const sk = streak.current;
      sk.n = sk.dir === dir && now - sk.at < 1200 ? sk.n + 1 : 0;
      sk.at = now;
      sk.dir = dir;
      const step = sk.n >= 8 ? 60000 : sk.n >= 3 ? 30000 : 10000;
      return seekBy(dir * step);
    }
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
      {upNext !== null && hasNext && (
        <div className="absolute right-12 bottom-12 w-[380px] rounded-[14px] bg-surface p-5" style={{ border: '1px solid var(--c-white-13)', boxShadow: '0 18px 40px -12px var(--c-black-70)' }}>
          <div className="text-[13px] font-semibold text-muted">{tr('Próximo episódio em {0} s', upNext)}</div>
          <div className="mt-1 text-[19px] font-bold ellipsis">{series ? episodeTitle(queue[index + 1].name, series.name, queue[index + 1].episode || index + 2) : queue[index + 1].name}</div>
          <div className="mt-3 h-1 rounded-sm bg-[var(--c-white-20)]">
            <div className="h-1 rounded-sm bg-accent" style={{ width: `${(10 - upNext) * 10}%`, transition: 'width 1s linear' }} />
          </div>
          <KeyHints className="mt-3" items={[[[{ text: 'OK' }], tr('ver já')], [['arrow_back'], tr('ficar neste')]]} />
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
          {time.duration > 0 && (
            <div className="mt-2 text-[14px] text-[var(--c-dim)] tabular">
              {tr('Faltam {0}, termina às {1}', clock(time.duration - pos), endsAt(time.duration - pos))}
            </div>
          )}
          <KeyHints
            className="mt-3"
            items={[
              [[{ text: 'OK' }], tr('pausa')],
              [['chevron_left', 'chevron_right'], tr('10 s, mais toques aceleram')],
              [['expand_more'], tr('opções')],
              ...(queue.length > 1 ? [[[{ text: 'CH±' }], hasNext ? tr('a seguir: {0}', queue[index + 1].name) : tr('episódio')] as [KeyCap[], string]] : []),
            ]}
          />
        </div>
      )}
    </div>
  );
}
