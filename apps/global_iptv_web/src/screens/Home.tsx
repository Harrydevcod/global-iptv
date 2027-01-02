import { useEffect, useMemo, useState } from 'react';
import logo from '../assets/logo.png';
import { useApp, useLibraryVersion, useProgressVersion } from '../app/state';
import { cachedEpg, formatTime, nowAndNext, progressOf, type EpgProgram } from '../core/epg';
import type { ChannelRef } from '../core/library';
import { Button, IconButton } from '../ui/Button';
import { FocusContext, useInitialFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import type { IconName } from '../ui/icons';
import { ChannelLogo } from '../ui/ChannelLogo';
import { PosterCard, POSTER_W } from '../ui/Poster';
import { loadListening } from '../audio/listening';
import { episodeTitle } from '../core/episodeTitle';
import { loadVod, peekVod } from '../core/vodCache';
import { filterAllowed } from '../app/state';
import type { VodItem } from '../core/xtream';
import { accountExpiry, daysLeft, shouldWarn } from '../core/expiry';
import { tr } from '../i18n';
import { loadLive, peekLive, type LiveData } from '../core/liveCache';
import { categoryCountry } from '../core/categories';
import { applyVodCountries, loadVodCountries } from '../core/vodCountries';
import type { Channel } from '../core/xtream';
import type { VodData } from '../core/vodCache';

// Ecrã inicial (porte de HomeScreen em lib/main.dart e lib/tv/home_widgets.dart).

type Nav = 'home' | 'live' | 'movies' | 'series' | 'search';
const navItems: [Nav, string, IconName][] = [
  ['home', 'Início', 'home'],
  ['live', 'TV', 'live_tv'],
  ['movies', 'Filmes', 'movie'],
  ['series', 'Séries', 'video_library'],
  ['search', 'Pesquisa', 'search'],
];

function NavButton({ label, icon, selected, onPress }: { label: string; icon: IconName; selected: boolean; onPress(): void }) {
  const { ref, focused } = useTv<HTMLDivElement>({ onEnterPress: onPress });
  const active = selected || focused;
  return (
    <div
      ref={ref}
      onClick={onPress}
      className="mx-[2px] flex flex-col items-center rounded-[20px] pt-2 pb-1 px-3"
      style={{ background: selected ? 'var(--c-primary-20)' : 'transparent', border: `2px solid ${focused ? 'var(--c-white)' : 'transparent'}` }}
    >
      <div className="flex items-center" style={{ color: active ? 'var(--c-white)' : 'var(--c-muted)' }}>
        <Icon name={icon} size={22} />
        <span className={`ml-[6px] text-[16px] ${selected ? 'font-extrabold' : 'font-medium'}`}>{label}</span>
      </div>
      <div className="mt-[3px] h-[3px] rounded-sm bg-accent" style={{ width: selected ? 22 : 0 }} />
    </div>
  );
}

function Clock() {
  const [now, setNow] = useState(new Date());
  useEffect(() => {
    const t = setInterval(() => setNow(new Date()), 20000);
    return () => clearInterval(t);
  }, []);
  return <span className="text-[22px] font-semibold">{formatTime(now)}</span>;
}

/** Cartão focável: cresce, contorno branco e brilho laranja (HomeTile). */
export function HomeTile({
  title,
  subtitle,
  icon,
  logoUrl,
  accent = 'var(--c-primary)',
  badge,
  progress,
  width,
  height = 118,
  focusKey,
  onPress,
}: {
  title: string;
  subtitle?: string;
  icon?: IconName;
  logoUrl?: string;
  accent?: string;
  badge?: IconName;
  progress?: number;
  width?: number;
  height?: number;
  focusKey?: string;
  onPress(): void;
}) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div className="p-[6px] flex-none" style={{ width: width ? width + 12 : undefined }}>
      <div
        ref={ref}
        onClick={onPress}
        className="flex flex-col rounded-[14px] p-[14px]"
        style={{
          height,
          transform: focused ? 'scale(1.06)' : undefined,
          transition: 'transform 120ms',
          background: focused ? 'var(--c-surface-focus)' : 'var(--c-surface)',
          border: focused ? '3px solid var(--c-white)' : '1px solid var(--c-white-13)',
          padding: focused ? 12 : 14,
          boxShadow: focused ? '0 0 0 3px var(--c-accent)' : undefined,
        }}
      >
        <div className="flex items-start">
          {logoUrl !== undefined ? <ChannelLogo url={logoUrl} name={title} size={40} /> : icon ? <Icon name={icon} size={28} style={{ color: accent }} /> : null}
          <div className="flex-1" />
          {badge && <Icon name={badge} size={18} style={{ color: 'var(--c-accent-soft)' }} />}
        </div>
        <div className="flex-1" />
        <div className="text-[17px] font-bold ellipsis">{title}</div>
        {subtitle && <div className="mt-[2px] text-[14px] text-muted ellipsis">{subtitle}</div>}
        {progress !== undefined && (
          <div className="mt-2 h-1 rounded-sm bg-[var(--c-white-20)]">
            <div className="h-1 rounded-sm bg-accent" style={{ width: `${Math.round(progress * 100)}%` }} />
          </div>
        )}
      </div>
    </div>
  );
}

/** Canal visto: o logótipo é o que se reconhece; o nome só aparece com o foco. */
function LogoTile({ name, logo, last, favorite, onPress }: { name: string; logo?: string; last: boolean; favorite: boolean; onPress(): void }) {
  const { ref, focused } = useTv<HTMLDivElement>({ onEnterPress: onPress });
  return (
    <div className="p-[6px] flex-none" style={{ width: 152 }}>
      <div
        ref={ref}
        onClick={onPress}
        className="relative flex items-center justify-center rounded-[14px]"
        style={{
          height: 104,
          transform: focused ? 'scale(1.08)' : undefined,
          transition: 'transform 120ms',
          background: focused ? 'var(--c-surface-focus)' : 'var(--c-surface)',
          border: focused ? '3px solid var(--c-white)' : '1px solid var(--c-white-13)',
          boxShadow: focused ? '0 0 0 3px var(--c-accent)' : undefined,
        }}
      >
        <ChannelLogo url={logo} name={name} size={76} />
        {favorite && <Icon name="star" size={16} className="absolute" style={{ right: 8, top: 8, color: 'var(--c-accent-soft)' }} />}
        {last && <span className="absolute rounded px-[6px] text-[12px] font-bold" style={{ left: 8, top: 8, background: 'var(--c-accent)', color: 'var(--c-bg)' }}>{tr('Último')}</span>}
      </div>
      <div className="mt-2 h-5 text-[14px] leading-5 text-center ellipsis" style={{ color: focused ? 'var(--c-ink)' : logo ? 'transparent' : 'var(--c-muted)' }}>{name}</div>
    </div>
  );
}

/** Fila horizontal com título; cima/baixo muda de fila, esquerda/direita anda nela. */
function HomeRow({ title, count, children, action }: { title: string; count: number; children: React.ReactNode; action?: React.ReactNode }) {
  const { ref, focusKey, hasFocusedChild } = useTv<HTMLDivElement>({ trackChildren: true, saveLastFocusedChild: true, focusable: count > 0 });
  return (
    <FocusContext.Provider value={focusKey}>
      <div className="pt-4">
        <div className="flex items-center pl-[6px] h-10">
          <span className="text-[22px] font-bold" style={{ color: hasFocusedChild ? 'var(--c-white)' : 'var(--c-ink-2)', transition: 'color 160ms' }}>{title}</span>
          {action && <div className="ml-3">{action}</div>}
        </div>
        {/* Altura pela fila mais alta e folga à volta: o cartão em foco cresce
            (escala + contorno) sem ser cortado nas pontas nem em cima/baixo. */}
        <div ref={ref} className="flex items-start overflow-x-auto overflow-y-hidden" style={{ padding: '12px 14px 14px', margin: '0 -14px' }}>
          {children}
          <div className="flex-none w-[14px]" />
        </div>
      </div>
    </FocusContext.Provider>
  );
}

/** Avatar do perfil ativo: abre "Quem está a ver?". */
function ProfileButton() {
  const app = useApp();
  const p = app.profile;
  const { ref, focused } = useTv<HTMLDivElement>({ onEnterPress: () => app.push({ name: 'profiles' }) });
  return (
    <div
      ref={ref}
      title={p.name}
      onClick={() => app.push({ name: 'profiles' })}
      className="w-9 h-9 rounded-lg flex items-center justify-center text-[16px] font-extrabold"
      style={{ background: p.color, boxShadow: focused ? '0 0 0 3px var(--c-white)' : undefined }}
    >
      {p.name.trim().charAt(0).toUpperCase()}
    </div>
  );
}

export function Home() {
  const app = useApp();
  useLibraryVersion();
  useProgressVersion();
  const recents = app.library?.recents ?? [];
  const favorites = app.library?.favorites ?? [];
  const myList = useMyList();
  const expiry = useExpiry();
  const listening = useMemo(() => loadListening(app.profile.id), [app.profile.id]);
  const discover = useDiscover();
  const watching = (app.progress?.entries ?? []).filter((e) => e.duration && e.position / e.duration < 0.95).slice(0, 12);
  const last = recents[0] ?? null;
  const [program, setProgram] = useState<EpgProgram | null>(null);
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });

  useInitialFocus(last || app.account ? 'hero-continue' : 'hero-connect', [!!last, !!app.account]);

  useEffect(() => {
    setProgram(null);
    const client = app.client;
    if (!last || !client) return;
    let alive = true;
    void cachedEpg(last.id, () => client.shortEpg(last)).then((p) => alive && setProgram(nowAndNext(p, new Date())[0]));
    return () => {
      alive = false;
    };
  }, [last?.id, app.client]);

  const onNav = (n: Nav) => {
    if (n === 'home') return;
    if (!app.client) return app.push({ name: 'login' });
    if (n === 'search') return app.push({ name: 'search' });
    app.push({ name: 'catalog', tab: n === 'movies' ? 1 : n === 'series' ? 2 : 0 });
  };
  const openCatalog = (tab: 0 | 1 | 2) => (app.client ? app.push({ name: 'catalog', tab }) : app.push({ name: 'login' }));
  const playRecent = (i: number) => app.push({ name: 'player', channels: recents.map(toChannel), index: i });

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="w-full h-full overflow-y-auto">
        <div style={{ padding: '27px 48px' }}>
          {/* Cabeçalho: logótipo, menu, modo anónimo, definições, perfil, relógio */}
          <div className="flex items-center px-[6px]">
            <img src={logo} width={44} height={44} alt="" />
            <span className="ml-[10px] text-[23px] font-extrabold">GLOBAL</span>
            <span className="text-[23px] font-extrabold text-accent">&nbsp;IPTV</span>
            <div className="ml-7 flex">
              {navItems.map(([id, label, icon]) => (
                <NavButton key={id} label={tr(label)} icon={icon} selected={id === 'home'} onPress={() => onNav(id)} />
              ))}
            </div>
            <div className="flex-1" />
            <IconButton
              icon="visibility_off"
              active={app.privateMode}
              color={app.privateMode ? 'var(--c-accent)' : undefined}
              title={tr('Modo anónimo')}
              onPress={() => {
                app.setPrivateMode(!app.privateMode);
                app.toast(app.privateMode ? tr('Modo anónimo desligado.') : tr('Modo anónimo ligado: nada fica no histórico até fechar a app.'));
              }}
            />
            <div className="w-2" />
            <IconButton icon="settings" title={tr('Definições')} onPress={() => app.push({ name: 'settings' })} />
            <div className="w-2" />
            <ProfileButton />
            <div className="w-3" />
            <Clock />
          </div>
          {expiry && (
            <div
              className="mt-[14px] mx-[6px] rounded-xl px-4 py-[10px] text-[15px] flex items-center"
              style={{ background: 'var(--c-accent-15)', color: 'var(--c-accent-soft)' }}
            >
              <Icon name="timer" size={20} />
              <span className="ml-2">{expiry}</span>
            </div>
          )}
          {app.privateMode && (
            <div className="mt-[14px] mx-[6px] rounded-xl px-4 py-2 text-[14px]" style={{ background: 'var(--c-accent-15)', color: 'var(--c-accent-soft)' }}>
              {tr('Modo anónimo ligado: os canais vistos não ficam guardados.')}
            </div>
          )}
          <div className="h-[22px]" />
          {/* Destaque: painel liso da marca, sem rótulo por cima do título. */}
          <div className="mx-[6px] rounded-[16px] px-8 py-[26px] bg-surface" style={{ border: '1px solid var(--c-white-08)' }}>
            <div className="text-[36px] font-extrabold leading-[1.1] tracking-[-0.5px] ellipsis">
              {last ? last.name : app.account ? tr('O que vai ver hoje?') : tr('A sua televisão, à sua maneira.')}
            </div>
            {!last && <div className="mt-2 text-[17px] text-muted">{app.account ? tr('Canais em direto, filmes e séries da sua conta.') : tr('Ligue a sua conta para ver canais em direto, filmes e séries.')}</div>}
            {last && program && (
              <>
                <div className="mt-3 text-[16px] ellipsis">
                  <span className="text-muted">{tr('Agora')}</span>
                  <span className="ml-3">{program.title}</span>
                  <span className="ml-3 text-muted tabular">{formatTime(program.start)}–{formatTime(program.end)}</span>
                </div>
                <div className="mt-2 h-[4px] w-[360px] rounded bg-[var(--c-white-15)]">
                  <div className="h-[4px] rounded bg-accent" style={{ width: `${Math.round(progressOf(program, new Date()) * 100)}%` }} />
                </div>
              </>
            )}
            <div className="mt-5 flex">
              {last ? (
                <>
                  <Button focusKey="hero-continue" icon="play_arrow" label={tr('Continuar a ver')} onPress={() => playRecent(0)} />
                  <div className="w-[14px]" />
                  <Button variant="outlined" icon="live_tv" label={tr('Todos os canais')} onPress={() => openCatalog(0)} />
                </>
              ) : app.account ? (
                <>
                  <Button focusKey="hero-continue" icon="live_tv" label={tr('TV em direto')} onPress={() => openCatalog(0)} />
                  <div className="w-[14px]" />
                  <Button variant="outlined" icon="movie" label={tr('Filmes')} onPress={() => openCatalog(1)} />
                </>
              ) : (
                <Button focusKey="hero-connect" icon="link" label={tr('Ligar Xtream')} onPress={() => app.push({ name: 'login' })} />
              )}
            </div>
          </div>
          {/* Atalhos do que não está no menu do topo: uma linha discreta, não uma grelha de cartões. */}
          <div className="flex items-center pt-5 pl-[6px]">
            <Button variant="outlined" icon="radio" label={tr('Rádio')} onPress={() => app.push({ name: 'radio' })} />
            <div className="w-3" />
            <Button variant="outlined" icon="podcasts" label={tr('Podcasts')} onPress={() => app.push({ name: 'podcasts' })} />
            {discover.guide.length > 0 && (
              <>
                <div className="w-3" />
                <Button variant="outlined" icon="grid_view" label={tr('Guia de TV')} onPress={() => app.push({ name: 'guide', channels: discover.guide, index: 0 })} />
              </>
            )}
            <div className="w-3" />
            <Button variant="outlined" icon="manage_accounts" label={tr('As minhas contas')} onPress={() => app.push({ name: 'accounts' })} />
          </div>
          {recents.length > 0 && (
            <HomeRow
              title={tr('Vistos recentemente')}
              count={recents.length}
              action={<Button variant="text" icon="edit" label={tr('Gerir')} onPress={() => app.push({ name: 'settings' })} />}
            >
              {recents.slice(0, 14).map((r, i) => (
                <LogoTile key={r.id} name={r.name} logo={r.logo} last={i === 0} favorite={!!app.library?.isFavorite(r.id)} onPress={() => playRecent(i)} />
              ))}
            </HomeRow>
          )}
          {favorites.length > 0 && (
            <HomeRow title={tr('Canais favoritos')} count={favorites.length}>
              {favorites.slice(0, 20).map((r, i) => (
                <LogoTile key={r.id} name={r.name} logo={r.logo} last={false} favorite={false} onPress={() => app.push({ name: 'player', channels: favorites.map(toChannel), index: i })} />
              ))}
            </HomeRow>
          )}
          {myList.length > 0 && (
            <HomeRow title={tr('A minha lista')} count={myList.length}>
              {myList.slice(0, 20).map((it) => (
                <PosterCard key={it.kind + it.id} item={it} progress={app.progress?.fraction(it)} onPress={() => app.push({ name: 'details', item: it })} />
              ))}
            </HomeRow>
          )}
          {watching.length > 0 && (
            <HomeRow title={tr('Continuar a ver')} count={watching.length}>
              {watching.map((e) => (
                <div key={(e.series ? 'ep' : e.item.kind) + e.item.id} className="flex-none p-[6px]">
                  <PosterCard
                    item={e.series ?? e.item}
                    progress={e.position / e.duration}
                    onPress={() => (e.series ? app.push({ name: 'episodes', series: e.series }) : app.push({ name: 'vod', queue: [e.item], index: 0 }))}
                  />
                  <div className="mt-2 text-[13.5px] text-muted ellipsis text-center" style={{ width: POSTER_W }}>
                    {e.series
                      ? episodeTitle(e.item.name, e.series.name, e.item.episode || 1)
                      : tr('Faltam {0} min', Math.max(1, Math.round((e.duration - e.position) / 60000)))}
                  </div>
                </div>
              ))}
            </HomeRow>
          )}
          {listening.length > 0 && (
            <HomeRow title={tr('Continuar a ouvir')} count={listening.length}>
              {listening.map((l) => (
                <HomeTile
                  key={l.url}
                  width={220}
                  title={l.title}
                  subtitle={l.kind === 'radio' ? tr('Rádio · {0}', l.subtitle) : l.position && l.duration ? tr('{0} · faltam {1} min', l.subtitle, Math.max(1, Math.round((l.duration - l.position) / 60))) : l.subtitle}
                  icon={l.kind === 'radio' ? 'radio' : 'podcasts'}
                  progress={l.kind === 'podcast' && l.position && l.duration ? l.position / l.duration : undefined}
                  onPress={() => app.push(l.kind === 'radio' ? { name: 'radio', play: l } : { name: 'podcasts', resume: l })}
                />
              ))}
            </HomeRow>
          )}
          {discover.country && (
            <HomeRow
              title={tr('{0} em direto', discover.country.name)}
              count={discover.country.channels.length}
              action={<Button variant="text" label={tr('Ver tudo ›')} onPress={() => openCatalog(0)} />}
            >
              {discover.country.channels.map((c, i) => (
                <LogoTile key={c.id} name={c.name} logo={c.logo} last={false} favorite={!!app.library?.isFavorite(c.id)} onPress={() => app.push({ name: 'player', channels: discover.country!.channels, index: i })} />
              ))}
            </HomeRow>
          )}
          {discover.movies.length > 0 && (
            <HomeRow title={tr('Novidades em Filmes')} count={discover.movies.length} action={<Button variant="text" label={tr('Ver tudo ›')} onPress={() => openCatalog(1)} />}>
              {discover.movies.map((it) => (
                <div key={it.id} className="flex-none p-[6px]">
                  <PosterCard item={it} progress={app.progress?.fraction(it)} onPress={() => app.push({ name: 'details', item: it })} />
                </div>
              ))}
            </HomeRow>
          )}
        </div>
      </div>
    </FocusContext.Provider>
  );
}

/** "A minha lista" do perfil, só com categorias permitidas (PIN e perfil Crianças). */
function useMyList(): VodItem[] {
  const app = useApp();
  const [, setV] = useState(0);
  const list = app.library?.myList ?? [];
  const client = app.client;
  const need = !!client && list.length > 0 && (!peekVod(client, 'movie') || !peekVod(client, 'series'));
  useEffect(() => {
    if (!need || !client) return;
    let alive = true;
    void Promise.all([loadVod(client, 'movie'), loadVod(client, 'series')])
      .catch(() => undefined)
      .then(() => alive && setV((x) => x + 1));
    return () => {
      alive = false;
    };
  }, [need, client]);
  if (!client) return [];
  // Sem as categorias carregadas não se sabe se está bloqueado: espera.
  const out: VodItem[] = [];
  for (const kind of ['movie', 'series'] as const) {
    const cats = peekVod(client, kind)?.categories;
    if (!cats) continue;
    const mine = list.filter((i) => i.kind === kind);
    const known = new Set(cats.map((c) => c.id));
    out.push(...filterAllowed(app, mine.filter((i) => known.has(i.categoryId)), cats).items);
  }
  return list.filter((i) => out.includes(i));
}

/** Texto do aviso quando a conta termina em 7 dias ou menos (ou já terminou). */
function useExpiry(): string | null {
  const app = useApp();
  const [exp, setExp] = useState<number | null>(null);
  useEffect(() => {
    setExp(null);
    const client = app.client;
    if (!client || app.account?.m3u) return;
    let alive = true;
    void accountExpiry(client).then((e) => alive && setExp(e));
    return () => {
      alive = false;
    };
  }, [app.client]);
  const days = daysLeft(exp);
  if (!shouldWarn(days)) return null;
  const d = new Date(exp!);
  const date = `${String(d.getDate()).padStart(2, '0')}/${String(d.getMonth() + 1).padStart(2, '0')}`;
  if (days! < 0) return tr('A sua conta terminou a {0}. Fale com o seu fornecedor para renovar.', date);
  if (days === 1) return tr('A sua conta termina amanhã ({0}). Fale com o seu fornecedor para renovar.', date);
  return tr('A sua conta termina daqui a {0} dias ({1}). Fale com o seu fornecedor para renovar.', days!, date);
}

export const toChannel = (r: ChannelRef) => ({ ...r, catchup: false });

/**
 * Conteúdo real para o Início: canais do país da pessoa e filmes mais recentes.
 * Carrega depois do 1.º desenho (o Início abre logo) e usa as cópias já na TV.
 */
function useDiscover(): { country: { name: string; channels: Channel[] } | null; movies: VodItem[]; guide: Channel[] } {
  const app = useApp();
  const client = app.client;
  const [live, setLive] = useState<LiveData | undefined>(() => (client ? peekLive(client) : undefined));
  const [movies, setMovies] = useState<VodData | undefined>(() => (client ? peekVod(client, 'movie') : undefined));
  useEffect(() => {
    setLive(client ? peekLive(client) : undefined);
    setMovies(client ? peekVod(client, 'movie') : undefined);
    if (!client) return;
    let alive = true;
    const t = setTimeout(() => {
      void loadLive(client)
        .then((d) => alive && setLive(d))
        .catch(() => undefined)
        .then(() => (alive && !client.account.m3u ? loadVod(client, 'movie') : undefined))
        .then((d) => alive && d && setMovies(d))
        .catch(() => undefined);
    }, 900);
    return () => {
      alive = false;
      clearTimeout(t);
    };
  }, [client]);
  const prefs = loadVodCountries(app.profile.id);
  const prefKey = prefs.codes.join(',');
  return useMemo(() => {
    let country: { name: string; channels: Channel[] } | null = null;
    let guide: Channel[] = [];
    if (live) {
      const ok = filterAllowed(app, live.channels, live.categories);
      guide = ok.items;
      const byCode = new Map<string, { name: string; ids: Set<string> }>();
      for (const c of ok.categories) {
        const cc = categoryCountry(c.name);
        if (!cc.code) continue;
        const e = byCode.get(cc.code) ?? { name: cc.name, ids: new Set<string>() };
        e.ids.add(c.id);
        byCode.set(cc.code, e);
      }
      for (const code of [...prefs.codes, 'CV', 'PT', 'BR']) {
        const e = byCode.get(code);
        if (!e) continue;
        const chans = ok.items.filter((ch) => e.ids.has(ch.categoryId));
        if (chans.length >= 3) {
          country = { name: e.name, channels: chans.slice(0, 24) };
          break;
        }
      }
    }
    let list: VodItem[] = [];
    if (movies) {
      const ok = filterAllowed(app, movies.items, movies.categories);
      const view = applyVodCountries(ok.items, ok.categories, prefs);
      const withCover = view.items.filter((i) => i.cover.trim());
      list = (withCover.length >= 6 ? withCover : view.items)
        .slice()
        .sort((a, b) => b.added - a.added)
        .slice(0, 20);
    }
    return { country, movies: list, guide };
  }, [live, movies, app.profile.id, prefKey]);
}
