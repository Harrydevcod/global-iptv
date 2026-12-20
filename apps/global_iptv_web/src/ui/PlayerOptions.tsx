import { useEffect, useState, type ReactNode } from 'react';
import { useBack } from '../app/back';
import { saveAspect } from '../core/aspectPrefs';
import { video, type Aspect, type Tracks } from '../player';
import { tr } from '../i18n';
import { FocusContext, setFocus, useTv } from './focus';
import { Icon } from './Icon';
import type { IconName } from './icons';

// Painel de opções do leitor (lib/tv/player_options.dart): áudio, legendas,
// sincronizar, proporção, favorito e estatísticas. O vídeo continua por trás.

const aspectLabels: Record<Aspect, string> = { fit: 'Ajustar', fill: 'Preencher', wide: '16:9', classic: '4:3' };

function Header({ children }: { children: ReactNode }) {
  return <div className="mt-4 mb-1 px-3 text-[13px] font-bold tracking-[0.5px] text-primary">{children}</div>;
}

function Note({ children }: { children: ReactNode }) {
  return <div className="px-3 py-1 text-[13px] text-muted">{children}</div>;
}

function Option({ label, selected, onPress, icon, focusKey, sub }: { label: string; selected?: boolean; onPress(): void; icon?: IconName; focusKey?: string; sub?: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div
      ref={ref}
      onClick={onPress}
      className="flex items-center min-h-[40px] rounded-xl px-3 my-[2px]"
      style={{ background: focused ? '#222b45' : 'transparent', boxShadow: focused ? '0 0 0 3px #fff' : undefined }}
    >
      <div className="w-6 flex-none">
        {icon ? <Icon name={icon} size={20} /> : selected ? <Icon name="check" size={20} style={{ color: '#ff9800' }} /> : null}
      </div>
      <div className="ml-2 min-w-0">
        <div className="text-[15px] ellipsis" style={{ color: selected ? '#ff9800' : undefined, fontWeight: selected ? 700 : 400 }}>{label}</div>
        {sub && <div className="text-[12px] text-muted ellipsis">{sub}</div>}
      </div>
    </div>
  );
}

function Step({ label, onPress, focusKey }: { label: string; onPress(): void; focusKey?: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div
      ref={ref}
      onClick={onPress}
      className="inline-flex items-center justify-center h-9 rounded-full px-3 mr-2 mb-2 text-[14px]"
      style={{ border: '1px solid rgba(255,255,255,0.3)', background: focused ? '#3b2f63' : 'transparent', boxShadow: focused ? '0 0 0 3px #fff' : undefined }}
    >
      {label}
    </div>
  );
}

export function formatDelay(ms: number): string {
  if (!ms) return tr('Sem atraso');
  const s = (Math.abs(ms) / 1000).toFixed(1).replace('.', ',');
  return ms > 0 ? tr('Legenda {0} s mais tarde', s) : tr('Legenda {0} s mais cedo', s);
}

export interface PlayerOptionsProps {
  /** Chave para guardar a proporção (ex.: live:123 ou vod). */
  aspectKey: string;
  favorite?: { on: boolean; toggle(): void };
  statsOn: boolean;
  onStats(on: boolean): void;
  onClose(): void;
}

export function PlayerOptions({ aspectKey, favorite, statsOn, onStats, onClose }: PlayerOptionsProps) {
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusKey: 'player-options', isFocusBoundary: true, trackChildren: true, focusable: true, scroll: false });
  const [tracks, setTracks] = useState<Tracks>(() => video.tracks());
  const [state, setState] = useState(video.state);

  // As faixas podem aparecer só depois de o vídeo começar.
  useEffect(() => {
    const t = setInterval(() => setTracks(video.tracks()), 1000);
    const off = video.subscribe(setState);
    const f = setTimeout(() => setFocus('opt-first'), 0);
    return () => {
      clearInterval(t);
      clearTimeout(f);
      off();
    };
  }, []);

  useBack(() => {
    onClose();
    return true;
  });

  const pickAudio = (id: number) => {
    video.selectAudio(id);
    setTimeout(() => setTracks(video.tracks()), 300);
  };
  const pickText = (id: number) => {
    video.selectText(id);
    setTimeout(() => setTracks(video.tracks()), 300);
  };
  const delay = (ms: number) => video.setSubtitleDelay(Math.round(ms / 100) * 100);
  const textId = tracks.textId;
  let first = true;
  const fk = () => {
    if (!first) return undefined;
    first = false;
    return 'opt-first';
  };

  return (
    <FocusContext.Provider value={focusKey}>
      <div
        ref={ref}
        className="absolute right-0 top-0 h-full w-[380px] overflow-y-auto px-4 py-6"
        style={{ background: 'rgba(9,14,28,0.94)', borderLeft: '1px solid rgba(255,255,255,0.13)', zIndex: 30 }}
      >
        <div className="flex items-center px-3">
          <Icon name="tune" size={24} />
          <span className="ml-3 text-[20px] font-bold">{tr('Opções')}</span>
        </div>

        <Header>{tr('Áudio')}</Header>
        {tracks.audio.length < 2 ? (
          <Note>{tracks.audio.length ? tracks.audio[0].label : tr('Faixa única')}</Note>
        ) : (
          tracks.audio.map((t) => <Option key={`a${t.id}`} focusKey={fk()} label={t.label} selected={t.id === tracks.audioId} onPress={() => pickAudio(t.id)} />)
        )}

        <Header>{tr('Legendas')}</Header>
        {tracks.text.length ? (
          <>
            <Option focusKey={fk()} label={tr('Desligadas')} selected={textId < 0} onPress={() => pickText(-1)} />
            {tracks.text.map((t) => (
              <Option key={`t${t.id}`} label={t.label} selected={t.id === textId} onPress={() => pickText(t.id)} />
            ))}
          </>
        ) : (
          <Note>{tr('Este vídeo não traz legendas.')}</Note>
        )}

        {textId >= 0 && (
          <>
            <Header>{tr('Sincronizar legenda')}</Header>
            <Note>{formatDelay(state.subtitleDelay)}</Note>
            <div className="px-3 pt-1 flex flex-wrap">
              {[-500, -100, 100, 500].map((d) => (
                <Step key={d} label={`${d > 0 ? '+' : '−'}${(Math.abs(d) / 1000).toFixed(1).replace('.', ',')} s`} onPress={() => delay(state.subtitleDelay + d)} />
              ))}
              {state.subtitleDelay !== 0 && <Step label={tr('Repor')} onPress={() => delay(0)} />}
            </div>
            <Note>{tr('− se a legenda vem atrasada, + se vem adiantada.')}</Note>
          </>
        )}

        <Header>{tr('Proporção')}</Header>
        {video.aspects().map((a) => (
          <Option
            key={a}
            focusKey={fk()}
            label={tr(aspectLabels[a])}
            selected={state.aspect === a}
            onPress={() => {
              video.setAspect(a);
              saveAspect(aspectKey, a);
            }}
          />
        ))}

        {favorite && (
          <>
            <Header>{tr('Favorito')}</Header>
            <Option
              icon={favorite.on ? 'star' : 'star_border'}
              label={favorite.on ? tr('Remover dos favoritos') : tr('Adicionar aos favoritos')}
              onPress={favorite.toggle}
            />
          </>
        )}

        <Header>{tr('Informação')}</Header>
        <Option
          icon="speed"
          label={statsOn ? tr('Esconder estatísticas') : tr('Estatísticas do vídeo')}
          sub={tr('Resolução, débito, reserva, imagens perdidas')}
          onPress={() => onStats(!statsOn)}
        />
      </div>
    </FocusContext.Provider>
  );
}

/** Janela de estatísticas (canto superior esquerdo), atualizada a cada segundo. */
export function StatsOverlay() {
  const [rows, setRows] = useState<[string, string][]>(() => video.stats());
  useEffect(() => {
    const t = setInterval(() => setRows(video.stats()), 1000);
    return () => clearInterval(t);
  }, []);
  return (
    <div className="absolute left-8 top-8 rounded-xl px-4 py-3 text-[13px]" style={{ background: 'rgba(9,14,28,0.85)', zIndex: 25, minWidth: 260 }}>
      {rows.map(([k, v]) => (
        <div key={k} className="flex">
          <span className="w-[130px] text-muted">{tr(k)}</span>
          <span className="font-bold">{v}</span>
        </div>
      ))}
    </div>
  );
}

/** Legenda por cima do vídeo (só em ecrã inteiro). */
export function SubtitleOverlay() {
  const [s, setS] = useState(video.state);
  useEffect(() => video.subscribe(setS), []);
  if (!s.active || !s.subtitle || s.rect.w < 1280) return null;
  return (
    <div className="absolute left-0 bottom-[60px] w-full flex justify-center pointer-events-none" style={{ zIndex: 20 }}>
      <div
        className="max-w-[1000px] rounded-lg px-4 py-1 text-center text-[30px] leading-[38px]"
        style={{ background: 'rgba(0,0,0,0.55)', textShadow: '0 0 4px #000, 0 0 2px #000', whiteSpace: 'pre-line' }}
      >
        {s.subtitle}
      </div>
    </div>
  );
}
