import { useEffect, useState } from 'react';
import logo from '../assets/logo.png';
import { useApp, useLibraryVersion, useProgressVersion } from '../app/state';
import { cachedEpg, formatTime, nowAndNext, progressOf, type EpgProgram } from '../core/epg';
import type { ChannelRef } from '../core/library';
import { Button, IconButton } from '../ui/Button';
import { FocusContext, useInitialFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import type { IconName } from '../ui/icons';
import { ChannelLogo } from '../ui/ChannelLogo';
import { tr } from '../i18n';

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
      style={{ background: selected ? 'rgba(167,124,255,0.2)' : 'transparent', border: `2px solid ${focused ? '#fff' : 'transparent'}` }}
    >
      <div className="flex items-center" style={{ color: active ? '#fff' : '#b6bfd3' }}>
        <Icon name={icon} size={20} />
        <span className={`ml-[6px] text-[14px] ${selected ? 'font-extrabold' : 'font-medium'}`}>{label}</span>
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
  accent = '#a77cff',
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
          background: focused ? '#222b45' : '#151b2d',
          border: focused ? '3px solid #fff' : '1px solid rgba(255,255,255,0.13)',
          padding: focused ? 12 : 14,
          boxShadow: focused ? '0 0 16px 1px rgba(255,152,0,0.53)' : undefined,
        }}
      >
        <div className="flex items-start">
          {logoUrl ? <ChannelLogo url={logoUrl} size={40} /> : icon ? <Icon name={icon} size={28} style={{ color: accent }} /> : null}
          <div className="flex-1" />
          {badge && <Icon name={badge} size={18} style={{ color: '#ffb74d' }} />}
        </div>
        <div className="flex-1" />
        <div className="text-[17px] font-bold ellipsis">{title}</div>
        {subtitle && <div className="text-[13px] text-muted ellipsis">{subtitle}</div>}
        {progress !== undefined && (
          <div className="mt-2 h-1 rounded-sm bg-[rgba(255,255,255,0.2)]">
            <div className="h-1 rounded-sm bg-accent" style={{ width: `${Math.round(progress * 100)}%` }} />
          </div>
        )}
      </div>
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
          {hasFocusedChild && <div className="w-1 h-5 mr-2 rounded-sm bg-accent" />}
          <span className="text-[22px] font-bold text-[#dfe4ee]">{title}</span>
          {action && <div className="ml-3">{action}</div>}
        </div>
        <div ref={ref} className="flex overflow-x-auto py-2" style={{ height: 130 + 16 }}>
          {children}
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
      style={{ background: p.color, boxShadow: focused ? '0 0 0 3px #fff' : undefined }}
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
  const watching = (app.progress?.entries ?? []).filter((e) => e.duration && e.position / e.duration < 0.95).slice(0, 12);
  const last = recents[0] ?? null;
  const [program, setProgram] = useState<EpgProgram | null>(null);
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });

  useInitialFocus(last ? 'hero-continue' : 'hero-connect', [!!last]);

  useEffect(() => {
    setProgram(null);
    const client = app.client;
    if (!last || !client) return;
    let alive = true;
    void cachedEpg(last.id, () => client.shortEpg(last.id)).then((p) => alive && setProgram(nowAndNext(p, new Date())[0]));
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
            <span className="ml-[10px] text-[24px] font-extrabold tracking-[1px]">GLOBAL</span>
            <span className="text-[24px] font-extrabold text-primary">&nbsp;IPTV</span>
            <div className="ml-7 flex">
              {navItems.map(([id, label, icon]) => (
                <NavButton key={id} label={tr(label)} icon={icon} selected={id === 'home'} onPress={() => onNav(id)} />
              ))}
            </div>
            <div className="flex-1" />
            <IconButton
              icon="visibility_off"
              active={app.privateMode}
              color={app.privateMode ? '#ff9800' : undefined}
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
          {app.privateMode && (
            <div className="mt-[14px] mx-[6px] rounded-xl px-4 py-2 text-[14px]" style={{ background: 'rgba(255,152,0,0.15)', color: '#ffb74d' }}>
              {tr('Modo anónimo ligado: os canais vistos não ficam guardados.')}
            </div>
          )}
          <div className="h-[22px]" />
          {/* Destaque */}
          <div className="mx-[6px] rounded-[20px] px-8 py-[26px]" style={{ background: 'linear-gradient(135deg, #2a1f55, #10172a 55%, #0d2a3a)', border: '1px solid rgba(255,255,255,0.13)' }}>
            <div className="text-[14px] font-bold tracking-[1.4px] text-accent">{last ? tr('CONTINUAR A VER') : tr('BEM-VINDO')}</div>
            <div className="mt-2 text-[36px] font-bold leading-[1.1] ellipsis">{last ? last.name : 'A sua televisão, à sua maneira.'}</div>
            {!last && <div className="mt-2 text-[17px] text-muted">{tr('Ligue a sua conta para ver canais em direto, filmes e séries.')}</div>}
            {last && program && (
              <>
                <div className="mt-3 text-[16px] ellipsis">
                  {tr('Agora')}: {program.title} · {formatTime(program.start)}–{formatTime(program.end)}
                </div>
                <div className="mt-2 h-[5px] w-[360px] rounded bg-[rgba(255,255,255,0.2)]">
                  <div className="h-[5px] rounded bg-accent" style={{ width: `${Math.round(progressOf(program, new Date()) * 100)}%` }} />
                </div>
              </>
            )}
            <div className="mt-5 flex">
              {last ? (
                <>
                  <Button focusKey="hero-continue" icon="play_arrow" label={tr('Ver agora')} onPress={() => playRecent(0)} />
                  <div className="w-[14px]" />
                  <Button variant="outlined" icon="live_tv" label={tr('Todos os canais')} onPress={() => openCatalog(0)} />
                </>
              ) : (
                <Button focusKey="hero-connect" icon="link" label={tr('Ligar Xtream')} onPress={() => app.push({ name: 'login' })} />
              )}
            </div>
          </div>
          {/* Explorar */}
          <div className="pt-4">
            <div className="pl-[6px] text-[22px] font-bold text-[#dfe4ee]">{tr('Explorar')}</div>
            <div className="flex py-3">
              <div className="flex-1"><HomeTile title={tr('TV em direto')} subtitle={tr('Canais e guia')} icon="live_tv" onPress={() => openCatalog(0)} /></div>
              <div className="flex-1"><HomeTile title={tr('Filmes')} subtitle={tr('Por categoria')} icon="movie" onPress={() => openCatalog(1)} /></div>
              <div className="flex-1"><HomeTile title={tr('Séries')} subtitle={tr('Temporadas e episódios')} icon="video_library" onPress={() => openCatalog(2)} /></div>
              <div className="flex-1">
                <HomeTile title={tr('As minhas contas')} subtitle={tr('Xtream guardadas')} icon="manage_accounts" accent="#ff9800" onPress={() => app.push({ name: 'accounts' })} />
              </div>
            </div>
          </div>
          {recents.length > 0 && (
            <HomeRow
              title={tr('Vistos recentemente')}
              count={recents.length}
              action={<Button variant="text" icon="edit" label={tr('Gerir')} onPress={() => app.push({ name: 'settings' })} />}
            >
              {recents.slice(0, 12).map((r, i) => (
                <HomeTile
                  key={r.id}
                  width={196}
                  title={r.name}
                  subtitle={i === 0 ? tr('Último canal') : undefined}
                  icon="tv"
                  logoUrl={r.logo}
                  badge={app.library?.isFavorite(r.id) ? 'star' : undefined}
                  onPress={() => playRecent(i)}
                />
              ))}
            </HomeRow>
          )}
          {watching.length > 0 && (
            <HomeRow title={tr('Continuar a ver')} count={watching.length}>
              {watching.map((e) => (
                <HomeTile
                  key={(e.series ? 'ep' : e.item.kind) + e.item.id}
                  width={196}
                  title={e.series ? e.series.name : e.item.name}
                  subtitle={e.series ? e.item.name : tr('Faltam {0} min', Math.max(1, Math.round((e.duration - e.position) / 60000)))}
                  icon={e.series ? 'video_library' : 'movie'}
                  progress={e.position / e.duration}
                  onPress={() =>
                    e.series
                      ? app.push({ name: 'episodes', series: e.series })
                      : app.push({ name: 'vod', queue: [e.item], index: 0 })
                  }
                />
              ))}
            </HomeRow>
          )}
        </div>
      </div>
    </FocusContext.Provider>
  );
}

export const toChannel = (r: ChannelRef) => ({ ...r, catchup: false });
