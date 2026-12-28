import { useEffect, useRef, useState } from 'react';
import { useApp } from '../app/state';
import { cachedEpg, formatTime, peekEpg, type EpgProgram } from '../core/epg';
import { canCatchUp } from '../core/catchup';
import { reminders } from '../core/reminders';
import { Icon } from '../ui/Icon';
import type { Channel } from '../core/xtream';
import { AppBar } from '../ui/AppBar';
import { IconButton } from '../ui/Button';
import { ChannelLogo } from '../ui/ChannelLogo';
import { FocusContext, useInitialFocus, useTv } from '../ui/focus';
import { tr } from '../i18n';

// "Guia de TV" em grelha (lib/tv/epg_grid.dart): 2 horas à vista em 4 colunas
// de 30 min, uma linha por canal. Setas andam de programa em programa e
// mudam a janela nas pontas; OK no programa que está a dar abre o canal.

const WINDOW = 2 * 3600000;
const STEP = 30 * 60000;
const ROW = 64;
const NAME_W = 180;
const epgKey = (id: string) => `${id}|grid`;

const floorHalfHour = (t: number) => t - (t % STEP);

function useRowsEpg(channels: Channel[], first: number, count: number, load: (c: Channel) => Promise<EpgProgram[]>) {
  const [, setV] = useState(0);
  useEffect(() => {
    const t = setTimeout(() => {
      for (const c of channels.slice(first, first + count)) {
        if (peekEpg(epgKey(c.id))) continue;
        void cachedEpg(epgKey(c.id), () => load(c)).then(() => setV((v) => v + 1));
      }
    }, 300);
    return () => clearTimeout(t);
  }, [first, count, channels]);
  return (c: Channel) => peekEpg(epgKey(c.id));
}

export function Guide({ channels, start }: { channels: Channel[]; start: number }) {
  const app = useApp();
  const client = app.client!;
  const nowMin = floorHalfHour(Date.now());
  // Com canais de arquivo, o guia recua até 24 h para o "Ver de novo".
  const archive = channels.some((c) => (c.archiveDays ?? 0) > 0);
  const earliest = archive ? floorHalfHour(Date.now() - 24 * 3600000) : nowMin;
  const [winStart, setWinStart] = useState(nowMin);
  const [row, setRow] = useState(Math.max(0, Math.min(start, channels.length - 1)));
  const [time, setTime] = useState(Date.now());
  const [, setMarks] = useState(0);
  const [height, setHeight] = useState(560);
  const [width, setWidth] = useState(1100);
  const [top, setTop] = useState(Math.max(0, row - 2));
  const { ref: screenRef, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });
  const visible = Math.max(1, Math.floor(height / ROW));
  const programsOf = useRowsEpg(channels, top, visible + 1, (c) => ((c.archiveDays ?? 0) > 0 ? client.dayEpg(c) : client.shortEpg(c, 12)));
  const winEnd = winStart + WINDOW;

  const cellsOf = (c: Channel) => (programsOf(c) ?? []).filter((p) => p.end.getTime() > winStart && p.start.getTime() < winEnd);
  const current = (c: Channel) => cellsOf(c).find((p) => p.start.getTime() <= time && p.end.getTime() > time) ?? null;

  const st = useRef({ row, time, winStart });
  st.current = { row, time, winStart };

  const move = (dir: string): boolean => {
    const { row: r, time: t, winStart: ws } = st.current;
    if (dir === 'up') {
      if (r === 0) return true;
      setRow(r - 1);
      return false;
    }
    if (dir === 'down') {
      if (r < channels.length - 1) setRow(r + 1);
      return false;
    }
    const list = (programsOf(channels[r]) ?? []).slice().sort((a, b) => a.start.getTime() - b.start.getTime());
    const i = list.findIndex((p) => p.start.getTime() <= t && p.end.getTime() > t);
    if (dir === 'right') {
      const next = i >= 0 ? list[i + 1] : list.find((p) => p.start.getTime() > t);
      const target = next ? next.start.getTime() : t + STEP;
      if (target >= ws + WINDOW) setWinStart(floorHalfHour(target));
      setTime(Math.max(target, ws));
      return false;
    }
    // esquerda
    const prev = i > 0 ? list[i - 1] : null;
    const target = prev ? Math.max(prev.start.getTime(), earliest) : t - STEP;
    if (target < earliest && ws <= earliest) return true; // já no início: vai para fora (nada à esquerda)
    if (target < ws) setWinStart(Math.max(earliest, floorHalfHour(target)));
    setTime(Math.max(target, earliest));
    return false;
  };

  const { ref, focused } = useTv<HTMLDivElement>({
    focusKey: 'guide-grid',
    scroll: false,
    onArrowPress: (dir) => move(dir),
    onEnterPress: () => {
      const c = channels[st.current.row];
      const p = current(c);
      const t = Date.now();
      if (p && p.end.getTime() <= t) {
        if (!canCatchUp(p, new Date(t), c.archiveDays ?? 0)) return app.toast(tr('{0} não guarda programas que já passaram.', c.name));
        void client.serverOffset().then((off) =>
          app.push({
            name: 'vod',
            index: 0,
            queue: [{ id: c.id, name: `${p.title} (${c.name}, ${formatTime(p.start)})`, kind: 'movie', ext: 'ts', categoryId: '', cover: c.logo, rating: '', added: 0, year: 0, url: client.catchupUrl(c, p, off), replay: true }],
          }),
        );
        return;
      }
      if (!p || p.start.getTime() <= t) return app.push({ name: 'player', channels, index: st.current.row });
      // Programa futuro: OK liga/desliga o lembrete.
      const on = reminders.toggle({ account: client.accountKey, channel: c, title: p.title, start: p.start.getTime() });
      setMarks((n) => n + 1);
      app.toast(on ? tr('Lembrete: {0} às {1} em {2}. A app avisa quando começar.', p.title, formatTime(p.start), c.name) : tr('Lembrete de {0} desligado.', p.title));
    },
  });
  useInitialFocus('guide-grid');

  useEffect(() => {
    if (ref.current) {
      setHeight(ref.current.clientHeight);
      setWidth(ref.current.clientWidth - NAME_W);
    }
  }, []);

  useEffect(() => {
    setTop((t) => (row < t ? row : row >= t + visible ? row - visible + 1 : t));
  }, [row, visible]);

  const shift = (d: number) => {
    const ws = Math.max(earliest, winStart + d * STEP);
    setWinStart(ws);
    setTime(Math.max(ws, Math.min(time, ws + WINDOW - 1)));
  };

  const px = (a: number, b: number) => (width * (b - a)) / WINDOW;
  const times = [0, 1, 2, 3].map((i) => new Date(winStart + i * STEP));
  const now = Date.now();

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={screenRef} className="w-full h-full flex flex-col">
        <AppBar
          title={tr('Guia de TV')}
          onBack={app.back}
          actions={
            <div className="flex items-center pr-2">
              <span className="mr-4 text-[14px] text-muted">{tr('OK num programa futuro: lembrete')}</span>
              <IconButton icon="chevron_left" title={tr('Mais cedo')} onPress={() => shift(-1)} />
              <IconButton icon="chevron_right" title={tr('Mais tarde')} onPress={() => shift(1)} />
            </div>
          }
        />
        <div className="flex h-9 items-center flex-none">
          <div style={{ width: NAME_W }} />
          {times.map((t) => (
            <div key={t.getTime()} className="text-[14px] font-bold text-accent" style={{ width: width / 4 }}>
              {formatTime(t)}
            </div>
          ))}
        </div>
        <div ref={ref} className="relative flex-1 min-h-0 overflow-hidden">
          {channels.slice(top, top + visible + 1).map((c, k) => {
            const r = top + k;
            const cells = cellsOf(c).sort((a, b) => a.start.getTime() - b.start.getTime());
            const loaded = !!programsOf(c);
            const sel = focused && r === row ? current(c) : null;
            return (
              <div key={c.id} className="absolute left-0 w-full flex" style={{ top: k * ROW, height: ROW }}>
                <div className="flex-none flex items-center px-3" style={{ width: NAME_W, background: r === row ? 'var(--c-primary-20)' : undefined }}>
                  <ChannelLogo url={c.logo} name={c.name} size={32} />
                  <span className="ml-2 text-[14px] leading-[17px]" style={{ display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>
                    {c.num || r + 1}&nbsp;&nbsp;{c.name}
                  </span>
                </div>
                <div className="relative flex-1">
                  {cells.length === 0 ? (
                    <Cell left={0} width={width} title={loaded ? tr('Sem informação do guia') : tr('A carregar…')} dim onAir={false} focused={focused && r === row} />
                  ) : (
                    cells.map((p) => {
                      const a = Math.max(p.start.getTime(), winStart);
                      const b = Math.min(p.end.getTime(), winEnd);
                      return (
                        <Cell
                          key={p.start.getTime()}
                          left={px(winStart, a)}
                          width={px(a, b)}
                          title={p.title}
                          onAir={p.start.getTime() <= now && p.end.getTime() > now}
                          past={p.end.getTime() <= now}
                          replay={canCatchUp(p, new Date(now), c.archiveDays ?? 0)}
                          reminder={p.start.getTime() > now && reminders.has(client.accountKey, c, p.start.getTime())}
                          focused={sel === p}
                          // O título do programa a dar começa depois da linha "agora", para não ficar tapado por ela.
                          inset={p.start.getTime() <= now && now < b ? Math.min(px(a, now) + 6, Math.max(0, px(a, b) - 120)) : 0}
                        />
                      );
                    })
                  )}
                </div>
              </div>
            );
          })}
          {now >= winStart && now < winEnd && <div className="absolute top-0 h-full w-[2px] bg-accent pointer-events-none" style={{ left: NAME_W + px(winStart, now) }} />}
        </div>
      </div>
    </FocusContext.Provider>
  );
}

function Cell({ left, width, title, onAir, focused, dim, past, replay, reminder, inset = 0 }: { left: number; width: number; title: string; onAir: boolean; focused: boolean; dim?: boolean; past?: boolean; replay?: boolean; reminder?: boolean; inset?: number }) {
  return (
    <div className="absolute top-0 h-full p-[2px]" style={{ left, width }}>
      <div
        className="h-full rounded-md px-2 py-[6px] text-[14px] leading-[17px] overflow-hidden"
        style={{
          background: focused ? 'var(--c-primary-container)' : onAir ? 'var(--c-surface-focus)' : past ? 'var(--c-bg-deep)' : 'var(--c-surface)',
          border: `3px solid ${focused ? 'var(--c-white)' : 'transparent'}`,
          color: dim || (past && !replay) ? 'var(--c-white-54)' : 'var(--c-white)',
          fontWeight: onAir ? 700 : 400,
          paddingLeft: 8 + inset,
        }}
      >
        <div className="flex items-start">
          {replay && <Icon name="replay" size={15} className="mr-1 flex-none text-accent" />}
          {reminder && <Icon name="notifications_active" size={15} className="mr-1 flex-none text-accent" />}
          <div style={{ display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>{title}</div>
        </div>
      </div>
    </div>
  );
}
