import { KeyHints, type KeyCap } from '../ui/KeyHints';
import { useEffect, useMemo, useRef, useState } from 'react';
import { learnIntro, offerSkip, sameLang, SeriesMemoryStore } from '../core/seriesMemory';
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
import { peekVod } from '../core/vodCache';
import { ZapList } from '../ui/ZapList';
import { MINI, miniVod } from '../core/miniVod';
import { useBack } from '../app/back';
import { buildZapGroups } from '../ui/zapGroups';
import { filterAllowed } from '../app/state';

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
  const [list, setList] = useState(false);
  const lastOk = useRef(0);
  const [stats, setStats] = useState(false);
  const [upNext, setUpNext] = useState<number | null>(null);
  // Memória da série (genérico, áudio, legendas) e "Ainda está a ver?".
  const seriesStore = useMemo(() => (series && client ? new SeriesMemoryStore(app.profiles.scoped(client.accountKey)) : null), [series?.id]);
  const [intro, setIntro] = useState(() => (series && seriesStore ? seriesStore.get(series.id).intro : undefined));
  const [still, setStill] = useState(false);
  const autoRuns = useRef(0);
  const dismissed = useRef(-1);
  const retried = useRef(-1);
  const resumeFrom = useRef(0);
  const streak = useRef({ n: 0, at: 0, dir: 0 });
  const osdTimer = useRef<ReturnType<typeof setTimeout>>();
  const seekTimer = useRef<ReturnType<typeof setTimeout>>();
  const item = queue[index];
  const st = useRef({ item, index, needsTime: true });
  // Voltar passa o vídeo ao mini-leitor em vez de o parar.
  const handoff = useRef(false);
  const urlRef = useRef('');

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
    // Uma vez por segundo (cada leitura do AVPlay pesa na TV); só redesenha
    // quando há algo no ecrã que precise da hora.
    const poll = setInterval(() => {
      const t = video.time();
      if (st.current.needsTime || t.duration - t.position < 31000) setTime(t);
      // Últimos 30 s de um episódio com outro a seguir: cartão "Próximo episódio".
      const { index: i } = st.current;
      if (series && i + 1 < queue.length && t.duration > 60000 && t.duration - t.position < 30000 && dismissed.current !== i) {
        setUpNext((u) => (u === null ? 10 : u));
      }
    }, 1000);
    const keep = setInterval(save, 10000);
    return () => {
      save();
      clearInterval(poll);
      clearInterval(keep);
      clearTimeout(osdTimer.current);
      clearTimeout(seekTimer.current);
      if (!handoff.current) video.stop();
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
    // Já a tocar no mini-leitor: só volta ao ecrã inteiro, sem reabrir.
    const fromMini = video.state.active && video.state.url === url;
    if (miniVod.get()) miniVod.set(null);
    urlRef.current = url;
    const startAt = again || (item.replay ? 0 : app.progress?.resumeAt(item, !!series) ?? 0);
    if (startAt && !again && !fromMini) app.toast(tr('A continuar em {0}.', clock(startAt)));
    const reused = video.play(
      url,
      FULL,
      {
        onFirstFrame: () => {
          setBuffering(false);
          // As faixas só aparecem depois de abrir: dá um momento ao motor.
          setTimeout(applySeriesTracks, 1500);
        },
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
          if (i + 1 >= queue.length) return app.back();
          if (series && ++autoRuns.current >= 3) return askStillWatching();
          setIndex(i + 1);
        },
      },
      { startAt, vod: true },
    );
    if (reused) {
      setBuffering(false);
      setTimeout(applySeriesTracks, 300);
    }
    video.setAspect(loadAspect('vod'));
  }, [index]);

  // Voltar: o vídeo continua no mini-leitor (canto) e a app volta ao ecrã anterior.
  useBack(() => {
    if (error || !urlRef.current || !video.state.active) return false;
    save();
    handoff.current = true;
    miniVod.set({ queue, index: st.current.index, series, url: urlRef.current });
    video.setRect(MINI);
    return false; // a app trata do resto (volta ao ecrã anterior)
  }, !options && !list && !still && upNext === null);

  // 3 episódios seguidos sem tocar no comando: pausa e pergunta (poupa a
  // ligação e não deixa a série correr com a TV sozinha).
  function askStillWatching() {
    autoRuns.current = 0;
    video.pause();
    setStill(true);
  }

  // Áudio e legendas escolhidos nesta série: repõe em cada episódio.
  function applySeriesTracks() {
    if (!series || !seriesStore) return;
    const m = seriesStore.get(series.id);
    const t = video.tracks();
    const a = m.audio ? t.audio.find((x) => sameLang(x.lang ?? x.label, m.audio)) : undefined;
    if (a && a.id !== t.audioId) video.selectAudio(a.id);
    if (m.text === 'off') {
      if (t.textId >= 0) video.selectText(-1);
    } else if (m.text) {
      const x = t.text.find((y) => sameLang(y.lang ?? y.label, m.text));
      if (x && x.id !== t.textId) video.selectText(x.id);
    }
  }

  function rememberSeriesTracks() {
    if (!series || !seriesStore) return;
    const t = video.tracks();
    const a = t.audio.find((x) => x.id === t.audioId);
    const x = t.text.find((y) => y.id === t.textId);
    seriesStore.update(series.id, { audio: a?.lang ?? a?.label, text: t.textId < 0 ? 'off' : x?.lang ?? x?.label });
  }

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
      if (++autoRuns.current >= 3) return askStillWatching();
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
      if (series && seriesStore && target > base) {
        const learned = learnIntro(intro, base, target);
        if (learned) setIntro(seriesStore.update(series.id, { intro: learned }).intro);
      }
    }, 450);
  };

  st.current = { item, index, needsTime: osd || seekTo !== null || (!!series && !!intro && time.position < intro.to + 2000) };
  const skipShown = !!series && !paused && !error && !still && upNext === null && seekTo === null && offerSkip(intro, time.position);

  useKeys((key) => {
    autoRuns.current = 0;
    if (still) {
      if (key === 'back') return false;
      setStill(false);
      return go(st.current.index + 1);
    }
    if ((key === 'ok' || key === 'playPause') && skipShown && intro) {
      video.seek(intro.to);
      showOsd(2000);
      return true;
    }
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
    // OK duas vezes = lista por cima do vídeo (episódios da série, ou filmes da
      // mesma categoria), como o Max Player. O 1.º OK pausou: o 2.º desfaz a pausa.
    if (key === 'ok' && !error && upNext === null) {
      const now = performance.now();
      if (now - lastOk.current < 700) {
        lastOk.current = 0;
        video.resume();
        setPaused(false);
        setOsd(false);
        return setList(true);
      }
      lastOk.current = now;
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
  }, !options && !list);

  const [view, setView] = useState('');
  // Lista por cima do vídeo: episódios (a fila do leitor) ou filmes da mesma categoria.
  const zap = useMemo(() => {
    if (!list || !item) return null;
    if (series || queue.length > 1) {
      return {
        title: series?.name ?? tr('A seguir'),
        items: queue.map((q, k) => ({ id: q.id, title: series ? episodeTitle(q.name, series.name, q.episode || k + 1) : q.name, image: q.cover || undefined })),
        current: index,
        pick: (i: number) => go(i),
      };
    }
    const vod = peekVod(client, 'movie');
    if (!vod) return null;
    const allowed = filterAllowed(app, vod.items, vod.categories);
    const built = buildZapGroups(allowed.items, allowed.categories, []);
    const key = built.lists.has(view) ? view : 'c:' + item.categoryId;
    const movies = built.lists.get(key) ?? [];
    if (!movies.length) return null;
    const at = movies.findIndex((m) => m.id === item.id);
    return {
      title: (() => { const g = built.groups.find((x) => x.id === key); return g?.full ?? g?.title ?? tr('Filmes'); })(),
      items: movies.map((m) => ({ id: m.id, title: m.name, subtitle: m.year ? String(m.year) : undefined, image: m.cover || undefined })),
      current: at,
      groups: built.groups,
      group: key,
      pick: (i: number) => {
        save();
        app.replace({ name: 'vod', queue: [movies[i]], index: 0 });
      },
    };
  }, [list, item?.id, queue, view]);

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
      {list && zap && (
        <ZapList
          title={zap.title}
          items={zap.items}
          current={zap.current}
          vod
          groups={zap.groups}
          group={zap.group}
          onGroup={setView}
          onPick={(i) => {
            setList(false);
            zap.pick(i);
          }}
          onClose={() => setList(false)}
        />
      )}
      {options && (
        <PlayerOptions
          aspectKey="vod"
          title={item?.name ?? ''}
          statsOn={stats}
          onStats={setStats}
          onClose={() => {
            rememberSeriesTracks();
            setOptions(false);
          }}
        />
      )}
      {skipShown && !options && (
        <div className="absolute right-12 bottom-[150px] flex items-center rounded-full px-5 py-3 text-[17px] font-bold" style={{ background: 'var(--c-white)', color: 'var(--c-bg)' }}>
          <Icon name="skip_next" size={22} />
          <span className="ml-2">{tr('Saltar genérico')}</span>
          <span className="ml-3 rounded px-2 text-[12px]" style={{ border: '1px solid var(--c-bg)' }}>OK</span>
        </div>
      )}
      {still && (
        <div className="absolute left-0 top-0 w-full h-full flex items-center justify-center" style={{ background: 'var(--c-bg-70)' }}>
          <div className="w-[520px] rounded-[14px] bg-surface p-6" style={{ border: '1px solid var(--c-white-13)' }}>
            <div className="text-[22px] font-bold">{tr('Ainda está a ver?')}</div>
            <div className="mt-2 text-[15px] text-muted">{series?.name}</div>
            <KeyHints className="mt-4" items={[[[{ text: 'OK' }], tr('continuar')], [['arrow_back'], tr('sair')]]} />
          </div>
        </div>
      )}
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
