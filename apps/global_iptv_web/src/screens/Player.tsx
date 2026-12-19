import { useEffect, useRef, useState } from 'react';
import type { Channel, LiveFormat, XtreamClient } from '../core/xtream';
import type { Engine } from '../core/storage';
import { createPlayer, type Player } from '../player';
import { wrapUrl } from '../platform/platform';
import { useKeys } from '../keys';

interface Props {
  client: XtreamClient;
  channels: Channel[];
  index: number;
  format: LiveFormat;
  engine: Engine;
  onIndex(i: number): void;
  onClose(): void;
}

export interface ZapStats {
  last: number | null;
  samples: number[];
}

/** Média sem os extremos quando há amostras suficientes. */
export function summarize(samples: number[]): { avg: number; best: number; worst: number } | null {
  if (!samples.length) return null;
  const sorted = samples.slice().sort((a, b) => a - b);
  const trimmed = sorted.length >= 5 ? sorted.slice(1, -1) : sorted;
  const avg = Math.round(trimmed.reduce((s, v) => s + v, 0) / trimmed.length);
  return { avg, best: sorted[0], worst: sorted[sorted.length - 1] };
}

export function PlayerScreen({ client, channels, index, format, engine, onIndex, onClose }: Props) {
  const host = useRef<HTMLDivElement>(null);
  const player = useRef<Player | null>(null);
  const [current, setCurrent] = useState(index);
  const [osd, setOsd] = useState(true);
  const [buffering, setBuffering] = useState(true);
  const [error, setError] = useState('');
  const [stats, setStats] = useState<ZapStats>({ last: null, samples: [] });
  const [digits, setDigits] = useState('');
  const zapStart = useRef(0);
  const osdTimer = useRef<ReturnType<typeof setTimeout>>();
  const digitTimer = useRef<ReturnType<typeof setTimeout>>();

  const channel = channels[current];

  function showOsd(ms = 5000) {
    setOsd(true);
    clearTimeout(osdTimer.current);
    osdTimer.current = setTimeout(() => setOsd(false), ms);
  }

  useEffect(() => {
    document.body.classList.add('playing');
    player.current = createPlayer(host.current!, engine);
    return () => {
      player.current?.destroy();
      player.current = null;
      document.body.classList.remove('playing');
      clearTimeout(osdTimer.current);
      clearTimeout(digitTimer.current);
    };
  }, [engine]);

  useEffect(() => {
    if (!channel || !player.current) return;
    setError('');
    setBuffering(true);
    onIndex(current);
    showOsd();
    zapStart.current = zapStart.current || performance.now();
    const started = zapStart.current;
    player.current.open(wrapUrl(client.liveUrl(channel, format)), {
      onFirstFrame: () => {
        const ms = Math.round(performance.now() - started);
        zapStart.current = 0;
        setStats((s) => ({ last: ms, samples: [...s.samples.slice(-49), ms] }));
      },
      onBuffering: setBuffering,
      onError: (msg) => {
        zapStart.current = 0;
        setError(msg);
        setBuffering(false);
        setOsd(true);
      },
    });
  }, [current, channel?.id, format, engine]);

  function zap(delta: number) {
    zapStart.current = performance.now();
    setCurrent((i) => (i + delta + channels.length) % channels.length);
  }

  function jumpTo(number: string) {
    const n = Number(number);
    const i = channels.findIndex((c, k) => (c.num || k + 1) === n);
    if (i >= 0 && i !== current) {
      zapStart.current = performance.now();
      setCurrent(i);
    }
  }

  useKeys((key) => {
    if (key === 'back') return onClose();
    if (key === 'chUp' || key === 'up') return zap(-1);
    if (key === 'chDown' || key === 'down') return zap(1);
    if (key === 'ok') {
      if (error) {
        zapStart.current = performance.now();
        setError('');
        const c = current;
        setCurrent(-1);
        setTimeout(() => setCurrent(c), 0);
        return;
      }
      return osd ? setOsd(false) : showOsd(8000);
    }
    if (key === 'info' || key === 'left' || key === 'right') return showOsd(8000);
    if (key.startsWith('digit')) {
      const next = (digits + key.slice(5)).slice(-4);
      setDigits(next);
      clearTimeout(digitTimer.current);
      digitTimer.current = setTimeout(() => {
        setDigits('');
        jumpTo(next);
      }, 1500);
      return;
    }
    return false;
  });

  const sum = summarize(stats.samples);
  const total = channels.length;

  return (
    <div className="w-full h-full relative" style={{ background: 'transparent' }}>
      <div ref={host} className="absolute left-0 top-0 w-full h-full" />
      {digits && <div className="absolute right-16 top-12 rounded-2xl bg-black/70 px-10 py-6 text-7xl font-bold text-accent">{digits}</div>}
      {buffering && !error && (
        <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center">
          <div className="h-24 w-24 rounded-full border-8 border-white/20 border-t-accent animate-spin" />
        </div>
      )}
      {error && (
        <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center">
          <div className="w-[900px] rounded-3xl bg-ink-900/95 p-12 border border-ink-700">
            <p className="text-4xl font-bold mb-4">Este canal não abriu</p>
            <p className="text-2xl text-slate-300 mb-8">{error}</p>
            <p className="text-2xl text-slate-400">OK tenta de novo · CH± muda de canal · Voltar sai · nas opções pode trocar TS/HLS</p>
          </div>
        </div>
      )}
      {osd && channel && (
        <div className="absolute left-0 bottom-0 w-full px-16 pb-14 pt-24" style={{ background: 'linear-gradient(transparent, rgba(5,7,13,0.92))' }}>
          <div className="flex items-center">
            <span className="text-5xl font-bold text-accent mr-8">{channel.num || current + 1}</span>
            {channel.logo && <img src={channel.logo} alt="" className="h-20 mr-8" />}
            <span className="text-5xl font-bold ellipsis flex-1">{channel.name}</span>
            <span className="text-2xl text-slate-400 ml-8">
              {current + 1}/{total}
            </span>
          </div>
          <div className="mt-6 text-2xl text-slate-300">
            <span className="mr-10">
              Zapping: <b className={stats.last !== null && stats.last <= 1500 ? 'text-green-400' : 'text-accent'}>{stats.last !== null ? `${stats.last} ms` : '…'}</b>
            </span>
            {sum && (
              <span className="mr-10">
                Média {sum.avg} ms · melhor {sum.best} · pior {sum.worst} ({stats.samples.length} trocas)
              </span>
            )}
            <span className="text-slate-500">
              {player.current?.name ?? ''} · {format.toUpperCase()}
            </span>
          </div>
        </div>
      )}
    </div>
  );
}

