import { useEffect, useState } from 'react';
import { audio, type AudioState } from '../audio/player';
import { IconButton } from './Button';
import { Icon } from './Icon';
import { Spinner } from './Spinner';
import { tr } from '../i18n';

export function useAudio(): AudioState {
  const [s, set] = useState(audio.state);
  useEffect(() => audio.subscribe(set), []);
  return s;
}

function clock(sec: number): string {
  const s = Math.max(0, Math.floor(sec));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const p = (n: number) => String(n).padStart(2, '0');
  return h ? `${h}:${p(m)}:${p(s % 60)}` : `${m}:${p(s % 60)}`;
}

/** Barra "A tocar" em baixo nos ecrãs de rádio e podcasts. */
export function NowPlaying() {
  const s = useAudio();
  if (!s.item) return null;
  const it = s.item;
  const frac = !it.live && s.duration > 0 ? s.position / s.duration : 0;
  return (
    <div className="flex-none bg-surface-bar px-6 py-3 flex items-center" style={{ borderTop: '1px solid var(--c-white-13)' }}>
      <div className="w-12 h-12 rounded-lg bg-poster flex items-center justify-center overflow-hidden flex-none">
        {it.image ? <img src={it.image} alt="" className="w-full h-full object-cover" /> : <Icon name={it.live ? 'radio' : 'podcasts'} size={28} />}
      </div>
      <div className="ml-4 flex-1 min-w-0">
        <div className="text-[17px] font-semibold ellipsis">{it.title}</div>
        <div className="text-[13px] text-muted ellipsis">
          {s.error ? <span className="text-[var(--c-danger)]">{tr('Não foi possível tocar. Experimente outra.')}</span> : s.loading ? tr('A ligar…') : it.live ? tr('Em direto') + (it.subtitle ? ` · ${it.subtitle}` : '') : `${clock(s.position)} / ${clock(s.duration)}${it.subtitle ? ` · ${it.subtitle}` : ''}`}
        </div>
        {!it.live && (
          <div className="mt-1 h-1 rounded bg-[var(--c-white-13)]">
            <div className="h-1 rounded bg-primary-fill" style={{ width: `${Math.round(frac * 100)}%` }} />
          </div>
        )}
      </div>
      {s.loading && !s.error && <Spinner size={22} />}
      {!it.live && <IconButton icon="fast_rewind" title={tr('Recuar 15 s')} onPress={() => audio.seekBy(-15)} />}
      <IconButton focusKey="np-toggle" icon={s.playing ? 'pause' : 'play_arrow'} title={s.playing ? tr('Pausa') : tr('Tocar')} onPress={() => audio.toggle()} />
      {!it.live && <IconButton icon="fast_forward" title={tr('Avançar 30 s')} onPress={() => audio.seekBy(30)} />}
      <IconButton icon="stop" title={tr('Parar')} onPress={() => audio.stop()} />
    </div>
  );
}
