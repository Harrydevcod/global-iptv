import { useEffect, useRef, useState } from 'react';
import { useApp } from '../app/state';
import { useBack } from '../app/back';
import { audio } from '../audio/player';
import { deviceCountry } from '../audio/radio';
import { fetchFeed, loadPodcasts, recordProgress, savePodcasts, searchPodcasts, type PodcastFeed, type PodcastResult } from '../audio/podcasts';
import { recordListening, removeListening, type Listened } from '../audio/listening';
import { AppBar } from '../ui/AppBar';
import { Button } from '../ui/Button';
import { FocusContext, setFocus, useInitialFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import { LazyImg } from '../ui/LazyImg';
import { NowPlaying, useAudio } from '../ui/NowPlaying';
import { Spinner } from '../ui/Spinner';
import { TextField } from '../ui/TextField';
import { tr } from '../i18n';

// Podcasts (lib/tv/podcasts_screen.dart): pesquisa, subscrições e episódios
// com retoma. Um só ecrã com três vistas; Voltar recua uma vista de cada vez.

function Row({ focusKey, title, subtitle, image, icon, right, active, onPress }: { focusKey: string; title: string; subtitle?: string; image?: string; icon: 'podcasts' | 'play_arrow'; right?: string; active?: boolean; onPress(): void }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  const [broken, setBroken] = useState(false);
  return (
    <div
      ref={ref}
      onClick={onPress}
      className="mt-2 rounded-[12px] bg-surface px-4 py-2 flex items-center"
      style={{ border: `1px solid ${active ? 'var(--c-accent)' : 'var(--c-white-13)'}`, boxShadow: focused ? '0 0 0 3px var(--c-white)' : undefined }}
    >
      <div className="w-11 h-11 rounded-lg bg-poster flex items-center justify-center overflow-hidden flex-none">
        {image && !broken ? <LazyImg src={image} width={44} className="w-full h-full object-cover" onError={() => setBroken(true)} /> : <Icon name={icon} size={24} />}
      </div>
      <div className="ml-4 flex-1 min-w-0">
        <div className={`text-[17px] ellipsis ${focused || active ? 'text-white font-semibold' : ''}`}>{title}</div>
        {subtitle && <div className="text-[13px] text-muted ellipsis">{subtitle}</div>}
      </div>
      {right && <div className="ml-3 text-[13px] text-accent flex-none">{right}</div>}
    </div>
  );
}

type View = { kind: 'home' } | { kind: 'results'; term: string; items: PodcastResult[] } | { kind: 'feed'; feed: PodcastFeed; from: 'home' | 'results' };

function clockLabel(sec: number): string {
  const m = Math.floor(sec / 60);
  return m >= 60 ? `${Math.floor(m / 60)} h ${m % 60} min` : `${m} min`;
}

export function Podcasts({ resume }: { resume?: Listened } = {}) {
  const app = useApp();
  const pid = app.profile.id;
  const prefs = useRef(loadPodcasts(pid));
  const [subs, setSubs] = useState(prefs.current.subs);
  const [view, setView] = useState<View>({ kind: 'home' });
  const [lastResults, setLastResults] = useState<View | null>(null);
  const [query, setQuery] = useState('');
  const [busy, setBusy] = useState('');
  const [error, setError] = useState('');
  const playing = useAudio();
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });
  useInitialFocus(subs.length ? 'pod-sub-0' : 'pod-search');
  useEffect(() => () => audio.stop(), []);
  useEffect(() => {
    const first = view.kind === 'home' ? (subs.length ? 'pod-sub-0' : 'pod-search') : view.kind === 'results' ? 'pod-res-0' : 'pod-follow';
    setTimeout(() => setFocus(first), 0);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [view]);

  useBack(() => {
    if (view.kind === 'feed') {
      setView(view.from === 'results' && lastResults ? lastResults : { kind: 'home' });
      return true;
    }
    if (view.kind === 'results') {
      setView({ kind: 'home' });
      return true;
    }
    return false;
  });

  async function search() {
    const term = query.trim();
    if (!term) return;
    setBusy(tr('A procurar podcasts…'));
    setError('');
    try {
      const items = await searchPodcasts(term, deviceCountry());
      const v: View = { kind: 'results', term, items };
      setLastResults(v);
      setView(v);
    } catch {
      setError(tr('Sem ligação ao catálogo de podcasts. Tente outra vez.'));
    } finally {
      setBusy('');
    }
  }

  async function open(url: string, from: 'home' | 'results') {
    setBusy(tr('A abrir o podcast…'));
    setError('');
    try {
      setView({ kind: 'feed', feed: await fetchFeed(url), from });
    } catch {
      setError(tr('Não foi possível abrir este podcast.'));
    } finally {
      setBusy('');
    }
  }

  const persist = () => savePodcasts(pid, prefs.current);
  const following = view.kind === 'feed' && subs.some((s) => s.url === view.feed.url);
  function follow(feed: PodcastFeed) {
    const p = prefs.current;
    p.subs = following ? p.subs.filter((s) => s.url !== feed.url) : [...p.subs, { url: feed.url, title: feed.title, image: feed.image }];
    setSubs(p.subs);
    persist();
    app.toast(following ? tr('Deixou de seguir {0}.', feed.title) : tr('A seguir {0}.', feed.title));
  }

  function playEpisode(feed: PodcastFeed, i: number) {
    const ep = feed.episodes[i];
    playAudio({ url: ep.url, title: ep.title, show: feed.title, image: feed.image, feedUrl: feed.url });
  }

  function playAudio(ep: { url: string; title: string; show: string; image: string; feedUrl: string }) {
    const startAt = prefs.current.progress[ep.url] ?? 0;
    const entry = { kind: 'podcast' as const, url: ep.url, title: ep.title, subtitle: ep.show, image: ep.image, ref: ep.feedUrl };
    recordListening(pid, { ...entry, position: startAt });
    audio.play({
      url: ep.url,
      title: ep.title,
      subtitle: ep.show,
      image: ep.image,
      startAt,
      onProgress: (pos, dur, done) => {
        recordProgress(prefs.current, ep.url, pos, dur, done);
        persist();
        if (done || !prefs.current.progress[ep.url]) {
          if (done || (dur > 0 && dur - pos < 30)) removeListening(pid, ep.url);
        } else recordListening(pid, { ...entry, position: pos, duration: dur }, true);
      },
    });
  }

  // Vindo de "Continuar a ouvir": toca já e abre a lista de episódios.
  useEffect(() => {
    if (!resume) return;
    playAudio({ url: resume.url, title: resume.title, show: resume.subtitle, image: resume.image, feedUrl: resume.ref });
    if (resume.ref) void open(resume.ref, 'home');
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const title = view.kind === 'feed' ? view.feed.title : view.kind === 'results' ? tr('Resultados: {0}', view.term) : tr('Podcasts');

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="w-full h-full flex flex-col">
        <AppBar title={title} onBack={() => (view.kind === 'home' ? app.back() : void goUp(setView, view, lastResults))} />
        <div className="flex-1 overflow-y-auto px-10 pb-6">
          <div className="w-[900px]">
            {view.kind === 'home' && (
              <>
                <div className="mt-4 flex items-center w-[640px]">
                  <div className="flex-1">
                    <TextField focusKey="pod-search" label={tr('Procurar podcasts')} value={query} onChange={setQuery} icon="search" dense pill onSubmit={() => void search()} />
                  </div>
                  <div className="w-3" />
                  <Button variant="outlined" label={tr('Procurar')} onPress={() => void search()} />
                </div>
                <div className="mt-6 text-[20px] font-bold">{tr('Os meus podcasts')}</div>
                {!subs.length && <div className="mt-2 text-[15px] text-muted">{tr('Procure um podcast e escolha "Seguir" para o ter aqui.')}</div>}
                {subs.map((s, i) => (
                  <Row key={s.url} focusKey={`pod-sub-${i}`} title={s.title} image={s.image} icon="podcasts" onPress={() => void open(s.url, 'home')} />
                ))}
              </>
            )}
            {view.kind === 'results' && (
              <>
                {!view.items.length && <div className="mt-6 text-[15px] text-muted">{tr('Nenhum podcast encontrado.')}</div>}
                {view.items.map((r, i) => (
                  <Row key={r.feedUrl} focusKey={`pod-res-${i}`} title={r.title} subtitle={r.author} image={r.image} icon="podcasts" onPress={() => void open(r.feedUrl, 'results')} />
                ))}
              </>
            )}
            {view.kind === 'feed' && (
              <>
                <div className="mt-4 flex items-center">
                  <Button focusKey="pod-follow" variant={following ? 'tonal' : 'filled'} icon={following ? 'check' : 'add'} label={following ? tr('A seguir') : tr('Seguir')} onPress={() => follow(view.feed)} />
                  <div className="ml-4 text-[13px] text-muted">{tr('{0} episódios', view.feed.episodes.length)}</div>
                </div>
                {view.feed.episodes.map((ep, i) => {
                  const at = prefs.current.progress[ep.url];
                  return (
                    <Row
                      key={ep.url + i}
                      focusKey={`pod-ep-${i}`}
                      title={ep.title}
                      subtitle={[ep.date, ep.duration].filter(Boolean).join(' · ')}
                      icon="play_arrow"
                      active={playing.item?.url === ep.url}
                      right={at ? tr('Continuar em {0}', clockLabel(at)) : undefined}
                      onPress={() => playEpisode(view.feed, i)}
                    />
                  );
                })}
              </>
            )}
            {busy && (
              <div className="mt-6 flex items-center text-muted">
                <Spinner size={20} />
                <span className="ml-3">{busy}</span>
              </div>
            )}
            {error && <div className="mt-6 text-[15px] text-[var(--c-danger)]">{error}</div>}
          </div>
        </div>
        <NowPlaying />
      </div>
    </FocusContext.Provider>
  );
}

function goUp(set: (v: View) => void, view: View, last: View | null): void {
  if (view.kind === 'feed') set(view.from === 'results' && last ? last : { kind: 'home' });
  else set({ kind: 'home' });
}
