import { useEffect, useState } from 'react';
import { useBack } from '../app/back';
import { tr } from '../i18n';
import { clamp, useKeys } from '../keys';
import { ChannelLogo } from './ChannelLogo';
import { Icon } from './Icon';
import { LazyImg } from './LazyImg';

// Lista por cima do vídeo em ecrã inteiro (como o Max Player): OK duas vezes
// abre-a com o que está a dar marcado; cima/baixo escolhe, OK troca sem sair
// do ecrã inteiro, Voltar ou seta esquerda fecha. O vídeo continua por trás.

export interface ZapItem {
  id: string;
  title: string;
  subtitle?: string;
  /** Canais: logótipo; filmes/episódios: capa. */
  logo?: string;
  image?: string;
  num?: number;
}

const ROWS = 9;
const ROW_H = 58;

export function ZapList({ title, items, current, onPick, onClose, vod }: { title: string; items: ZapItem[]; current: number; onPick(i: number): void; onClose(): void; vod?: boolean }) {
  const [cursor, setCursor] = useState(Math.max(0, current));
  const [top, setTop] = useState(Math.max(0, current - Math.floor(ROWS / 2)));
  const n = items.length;

  useEffect(() => {
    setTop((t) => (cursor < t ? cursor : cursor >= t + ROWS ? cursor - ROWS + 1 : t));
  }, [cursor]);

  useBack(() => {
    onClose();
    return true;
  });

  useKeys((key) => {
    if (key === 'back') return false; // useBack
    if (key === 'up' || key === 'chUp') return setCursor((c) => (c - 1 + n) % n);
    if (key === 'down' || key === 'chDown') return setCursor((c) => (c + 1) % n);
    // Direita salta uma página (listas grandes).
    if (key === 'right') return setCursor((c) => clamp(c + ROWS, 0, n - 1));
    if (key === 'left') return onClose();
    if (key === 'ok') {
      if (cursor === current) return onClose();
      return onPick(cursor);
    }
    return true; // o leitor por trás não recebe teclas enquanto a lista está aberta
  });

  const rows = items.slice(top, top + ROWS);
  return (
    <div className="absolute left-0 top-0 h-full flex" style={{ zIndex: 40, width: 470 }}>
      {/* Fundo quase opaco: a lista tem de ler-se por cima de qualquer imagem. */}
      <div className="h-full w-full flex flex-col py-6 pl-6 pr-8" style={{ background: 'linear-gradient(90deg, var(--c-bg) 0%, var(--c-bg) 82%, transparent 100%)', opacity: 0.95 }}>
        <div className="flex items-center">
          <Icon name="view_list" size={22} style={{ color: 'var(--c-accent)' }} />
          <div className="ml-2 text-[18px] font-bold truncate">{title}</div>
          <div className="ml-auto text-[13px] text-muted tabular">{tr('{0} de {1}', cursor + 1, n)}</div>
        </div>
        <div className="mt-3 relative" style={{ height: ROWS * ROW_H }}>
          {rows.map((it, k) => {
            const i = top + k;
            const active = i === cursor;
            const playing = i === current;
            return (
              <div
                key={it.id + ':' + i}
                className="absolute left-0 w-full flex items-center rounded-[10px] px-3"
                style={{
                  top: k * ROW_H,
                  height: ROW_H - 6,
                  background: active ? 'var(--c-primary-32)' : 'transparent',
                  outline: active ? '2px solid var(--c-accent)' : 'none',
                }}
              >
                {it.num !== undefined && <div className="w-10 flex-none text-[14px] text-muted tabular">{it.num}</div>}
                {vod ? (
                  it.image ? (
                    <div className="w-[30px] h-[44px] flex-none rounded overflow-hidden bg-surface">
                      <LazyImg src={it.image} width={60} className="w-full h-full object-cover" />
                    </div>
                  ) : null
                ) : (
                  <ChannelLogo name={it.title} url={it.logo} size={40} />
                )}
                <div className={`${vod && !it.image ? '' : 'ml-3 '}min-w-0 flex-1`}>
                  <div className="text-[16px] truncate" style={{ fontWeight: active ? 700 : 500 }}>{it.title}</div>
                  {it.subtitle && <div className="text-[12.5px] text-muted truncate">{it.subtitle}</div>}
                </div>
                {playing && <Icon name="play_arrow" size={20} style={{ color: 'var(--c-accent)' }} />}
              </div>
            );
          })}
        </div>
        <div className="mt-auto pt-3 text-[12.5px] text-[var(--c-dim)]">{tr('OK muda · cima/baixo escolhe · direita: página seguinte · Voltar fecha')}</div>
      </div>
    </div>
  );
}
