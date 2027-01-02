import { useEffect, useMemo, useRef, useState } from 'react';
import { useApp } from '../app/state';
import { audio } from '../audio/player';
import { loadRadio, radioCountries, saveRadio, searchStations, toggleFavorite, type RadioStation } from '../audio/radio';
import { recordListening, type Listened } from '../audio/listening';
import { AppBar } from '../ui/AppBar';
import { Button, IconButton } from '../ui/Button';
import { FocusContext, useInitialFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import { LazyImg } from '../ui/LazyImg';
import { NowPlaying, useAudio } from '../ui/NowPlaying';
import { Spinner } from '../ui/Spinner';
import { TextField } from '../ui/TextField';
import { tr } from '../i18n';

// Rádio (lib/tv/radio_screen.dart): favoritos, estações do país e pesquisa
// por nome no Radio Browser. A rádio pára ao sair deste ecrã.

function Chip({ label, active, onPress, focusKey }: { label: string; active: boolean; onPress(): void; focusKey?: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div
      ref={ref}
      onClick={onPress}
      className={`mr-2 px-4 h-9 rounded-full flex items-center text-[15px] flex-none ${active ? 'bg-primary-container text-white' : 'text-muted'}`}
      style={{ border: '1px solid var(--c-white-13)', boxShadow: focused ? '0 0 0 3px var(--c-white)' : undefined }}
    >
      {label}
    </div>
  );
}

function StationRow({ s, playing, favorite, onPlay, onFavorite, focusKey }: { s: RadioStation; playing: boolean; favorite: boolean; onPlay(): void; onFavorite(): void; focusKey: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPlay });
  const [broken, setBroken] = useState(false);
  return (
    <div className="flex items-center mt-2">
      <div
        ref={ref}
        onClick={onPlay}
        className="flex-1 min-w-0 rounded-[12px] bg-surface px-4 py-2 flex items-center"
        style={{ border: `1px solid ${playing ? 'var(--c-accent)' : 'var(--c-white-13)'}`, boxShadow: focused ? '0 0 0 3px var(--c-white)' : undefined }}
      >
        <div className="w-11 h-11 rounded-lg bg-poster flex items-center justify-center overflow-hidden flex-none">
          {s.image && !broken ? <LazyImg src={s.image} width={44} className="w-full h-full object-contain" onError={() => setBroken(true)} /> : <Icon name="radio" size={24} />}
        </div>
        <div className="ml-4 flex-1 min-w-0">
          <div className={`text-[17px] ellipsis ${focused || playing ? 'text-white font-semibold' : ''}`}>{s.name}</div>
          <div className="text-[13px] text-muted ellipsis">{[s.country, s.tags.split(',').slice(0, 3).join(', ')].filter(Boolean).join(' · ')}</div>
        </div>
        {playing && <Icon name="play_arrow" size={22} style={{ color: 'var(--c-accent)' }} />}
      </div>
      <IconButton icon={favorite ? 'star' : 'star_border'} active={favorite} color={favorite ? 'var(--c-accent)' : undefined} title={favorite ? tr('Tirar dos favoritos') : tr('Pôr nos favoritos')} onPress={onFavorite} />
    </div>
  );
}

type Mode = { kind: 'favorites' } | { kind: 'country'; code: string } | { kind: 'search'; text: string };

export function Radio({ play: resume }: { play?: Listened } = {}) {
  const app = useApp();
  const pid = app.profile.id;
  const [prefs, setPrefs] = useState(() => loadRadio(pid));
  const [mode, setMode] = useState<Mode>(() => (prefs.favorites.length ? { kind: 'favorites' } : { kind: 'country', code: prefs.country }));
  const [query, setQuery] = useState('');
  const [list, setList] = useState<RadioStation[]>([]);
  const [busy, setBusy] = useState(false);
  const [failed, setFailed] = useState(false);
  const cache = useRef(new Map<string, RadioStation[]>());
  const playing = useAudio();
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });
  useInitialFocus(prefs.favorites.length ? 'radio-fav' : `radio-c-${prefs.country}`);
  useEffect(() => () => audio.stop(), []);

  useEffect(() => {
    if (mode.kind === 'favorites') return;
    const key = mode.kind === 'country' ? `c:${mode.code}` : `n:${mode.text}`;
    const hit = cache.current.get(key);
    if (hit) return setList(hit);
    let live = true;
    setBusy(true);
    setFailed(false);
    setList([]);
    searchStations(mode.kind === 'country' ? { country: mode.code } : { name: mode.text })
      .then((r) => {
        cache.current.set(key, r);
        if (live) setList(r);
      })
      .catch(() => live && setFailed(true))
      .finally(() => live && setBusy(false));
    return () => {
      live = false;
    };
  }, [mode]);

  const shown = mode.kind === 'favorites' ? prefs.favorites : list;
  const favIds = useMemo(() => new Set(prefs.favorites.map((f) => f.id)), [prefs.favorites]);
  const update = (next: typeof prefs) => {
    setPrefs(next);
    saveRadio(pid, next);
  };
  const pickCountry = (code: string) => {
    update({ ...prefs, country: code });
    setMode({ kind: 'country', code });
  };
  const play = (s: RadioStation) => {
    audio.play({ url: s.url, title: s.name, subtitle: s.country, image: s.image, live: true });
    recordListening(pid, { kind: 'radio', url: s.url, title: s.name, subtitle: s.country, image: s.image, ref: s.id });
  };
  // Vindo de "Continuar a ouvir": toca já.
  useEffect(() => {
    if (resume) play({ id: resume.ref, name: resume.title, url: resume.url, country: resume.subtitle, tags: '', image: resume.image });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="w-full h-full flex flex-col">
        <AppBar title={tr('Rádio')} onBack={app.back} />
        <div className="flex-none px-10 pt-4">
          <div className="flex items-center overflow-hidden">
            <Chip focusKey="radio-fav" label={tr('Favoritas ({0})', prefs.favorites.length)} active={mode.kind === 'favorites'} onPress={() => setMode({ kind: 'favorites' })} />
            {radioCountries.map((c) => (
              <Chip key={c.code} focusKey={`radio-c-${c.code}`} label={c.name} active={mode.kind === 'country' && mode.code === c.code} onPress={() => pickCountry(c.code)} />
            ))}
          </div>
          <div className="mt-3 flex items-center w-[640px]">
            <div className="flex-1">
              <TextField label={tr('Procurar rádio pelo nome')} value={query} onChange={setQuery} icon="search" dense pill onSubmit={() => query.trim() && setMode({ kind: 'search', text: query.trim() })} />
            </div>
            <div className="w-3" />
            <Button variant="outlined" label={tr('Procurar')} onPress={() => query.trim() && setMode({ kind: 'search', text: query.trim() })} />
          </div>
        </div>
        <div className="flex-1 overflow-y-auto px-10 pb-6">
          <div className="w-[900px]">
            {busy && (
              <div className="mt-6 flex items-center text-muted">
                <Spinner size={20} />
                <span className="ml-3">{tr('A procurar rádios…')}</span>
              </div>
            )}
            {failed && <div className="mt-6 text-[15px] text-[var(--c-danger)]">{tr('Sem ligação ao diretório de rádios. Tente outra vez.')}</div>}
            {!busy && !failed && !shown.length && (
              <div className="mt-6 text-[15px] text-muted">{mode.kind === 'favorites' ? tr('Ainda não tem rádios favoritas. Escolha um país e carregue na estrela.') : tr('Nenhuma rádio encontrada.')}</div>
            )}
            {shown.map((s, i) => (
              <StationRow
                key={s.id}
                focusKey={`radio-s-${i}`}
                s={s}
                playing={playing.item?.url === s.url}
                favorite={favIds.has(s.id)}
                onPlay={() => play(s)}
                onFavorite={() => update(toggleFavorite(prefs, s))}
              />
            ))}
          </div>
        </div>
        <NowPlaying />
      </div>
    </FocusContext.Provider>
  );
}
