import { useEffect, useState } from 'react';
import { useBack } from '../app/back';
import { tr } from '../i18n';
import { useKeys } from '../keys';
import { ChannelLogo } from './ChannelLogo';
import { Icon } from './Icon';
import { LazyImg } from './LazyImg';

// Lista por cima do vídeo em ecrã inteiro (como o Max Player): OK duas vezes
// abre-a com o que está a dar marcado; cima/baixo escolhe, OK troca sem sair
// do ecrã inteiro, Voltar ou seta direita fecha. O vídeo continua por trás.

export interface ZapItem {
  id: string;
  title: string;
  subtitle?: string;
  /** Canais: logótipo; filmes/episódios: capa. */
  logo?: string;
  image?: string;
  num?: number;
}

/** Categoria para a coluna de grupos (seta esquerda). [header] = título de país. */
export interface ZapGroup {
  id: string;
  title: string;
  count?: number;
  header?: boolean;
  /** Título da lista quando aberto (ex.: "Portugal – Desporto"). */
  full?: string;
}

const ROWS = 9;
const ROW_H = 58;

export function ZapList({
  title,
  items,
  current,
  onPick,
  onClose,
  vod,
  groups,
  group,
  onGroup,
}: {
  title: string;
  items: ZapItem[];
  current: number;
  onPick(i: number): void;
  onClose(): void;
  vod?: boolean;
  /** Países e categorias: seta esquerda abre-os; OK num deles mostra os canais dele. */
  groups?: ZapGroup[];
  group?: string;
  onGroup?(id: string): void;
}) {
  const [cursor, setCursor] = useState(Math.max(0, current));
  const [top, setTop] = useState(Math.max(0, current - Math.floor(ROWS / 2)));
  const [picking, setPicking] = useState(false);
  const [gCursor, setGCursor] = useState(0);
  const [gTop, setGTop] = useState(0);
  const n = items.length;
  const gs = groups ?? [];

  // Lista nova (outra categoria): começa no que está a dar, se estiver nela.
  useEffect(() => {
    const c = Math.max(0, current);
    setCursor(c);
    setTop(Math.max(0, c - Math.floor(ROWS / 2)));
  }, [items]);
  useEffect(() => {
    setTop((t) => (cursor < t ? cursor : cursor >= t + ROWS ? cursor - ROWS + 1 : t));
  }, [cursor]);
  useEffect(() => {
    setGTop((t) => (gCursor < t ? Math.max(0, gs[gCursor - 1]?.header ? gCursor - 1 : gCursor) : gCursor >= t + ROWS ? gCursor - ROWS + 1 : t));
  }, [gCursor]);

  const openGroups = () => {
    if (!gs.length) return;
    const i = Math.max(0, gs.findIndex((g) => g.id === group && !g.header));
    const at = gs[i]?.header ? i + 1 : i;
    setGCursor(at);
    setGTop(Math.max(0, at - Math.floor(ROWS / 2)));
    setPicking(true);
  };
  /** Próxima linha de grupo (salta os títulos de país). */
  const stepGroup = (d: number) =>
    setGCursor((c) => {
      let k = c;
      for (let t = 0; t < gs.length; t++) {
        k = (k + d + gs.length) % gs.length;
        if (!gs[k].header) return k;
      }
      return c;
    });

  useBack(() => {
    if (picking) setPicking(false);
    else onClose();
    return true;
  });

  useKeys((key) => {
    if (key === 'back') return false; // useBack
    if (picking) {
      if (key === 'up' || key === 'chDown') return stepGroup(-1);
      if (key === 'down' || key === 'chUp') return stepGroup(1);
      if (key === 'right') return setPicking(false);
      if (key === 'ok') {
        const g = gs[gCursor];
        setPicking(false);
        if (g && !g.header) onGroup?.(g.id);
        return;
      }
      return true;
    }
    if (key === 'left') return openGroups();
    // CH+ = seguinte (como no ecrã inteiro); setas seguem a lista.
    if (key === 'up' || key === 'chDown') return setCursor((c) => (c - 1 + n) % n);
    if (key === 'down' || key === 'chUp') return setCursor((c) => (c + 1) % n);
    // Como na app PC/Android: seta direita fecha (a lista está à esquerda).
    if (key === 'right') return onClose();
    if (key === 'ok') {
      if (cursor === current) return onClose();
      return onPick(cursor);
    }
    return true; // o leitor por trás não recebe teclas enquanto a lista está aberta
  });

  const rows = items.slice(top, top + ROWS);
  if (picking) {
    const grows = gs.slice(gTop, gTop + ROWS + 2);
    return (
      <div className="absolute left-0 top-0 h-full flex" style={{ zIndex: 40, width: 530 }}>
        <div className="h-full w-full flex flex-col py-6 pl-6" style={{ paddingRight: 84, background: 'linear-gradient(90deg, var(--c-bg) 0%, var(--c-bg) 88%, transparent 100%)', opacity: 0.96 }}>
          <div className="flex items-center">
            <Icon name="apps" size={22} style={{ color: 'var(--c-accent)' }} />
            <div className="ml-2 min-w-0 flex-1 text-[18px] font-bold truncate">{tr('Países e categorias')}</div>
          </div>
          <div className="mt-3 relative overflow-hidden" style={{ height: ROWS * ROW_H }}>
            {(() => {
              let y = 0;
              return grows.map((g, k) => {
                const i = gTop + k;
                const h = g.header ? 34 : ROW_H;
                const at = y;
                y += h;
                if (g.header)
                  return (
                    <div key={g.id} className="absolute left-0 w-full px-3 flex items-end text-[13px] font-semibold text-muted truncate" style={{ top: at, height: h - 6 }}>
                      {g.title}
                    </div>
                  );
                const active = i === gCursor;
                return (
                  <div
                    key={g.id}
                    className="absolute left-0 w-full flex items-center rounded-[10px] px-3"
                    style={{ top: at, height: h - 6, background: active ? 'var(--c-primary-32)' : 'transparent', outline: active ? '2px solid var(--c-accent)' : 'none' }}
                  >
                    <div className={`min-w-0 flex-1 text-[16px] ${active ? 'line-clamp-2 leading-[19px] break-words' : 'truncate'}`} style={{ fontWeight: active ? 700 : 500 }}>{g.title}</div>
                    {g.count !== undefined && <div className="ml-3 flex-none text-[13px] text-muted tabular">{g.count}</div>}
                    {g.id === group && <Icon name="play_arrow" size={20} style={{ color: 'var(--c-accent)' }} />}
                  </div>
                );
              });
            })()}
          </div>
          <div className="mt-auto pt-3 text-[13.5px] text-[var(--c-dim)]">{tr('OK abre · Voltar ou direita volta aos canais')}</div>
        </div>
      </div>
    );
  }
  return (
    <div className="absolute left-0 top-0 h-full flex" style={{ zIndex: 40, width: 530 }}>
      {/* Fundo quase opaco: a lista tem de ler-se por cima de qualquer imagem. */}
      <div className="h-full w-full flex flex-col py-6 pl-6" style={{ paddingRight: 84, background: 'linear-gradient(90deg, var(--c-bg) 0%, var(--c-bg) 88%, transparent 100%)', opacity: 0.96 }}>
        <div className="flex items-center">
          <Icon name="view_list" size={22} style={{ color: 'var(--c-accent)' }} />
          <div className="ml-2 min-w-0 flex-1 text-[18px] font-bold truncate">{title}</div>
          <div className="ml-3 flex-none text-[13px] text-muted tabular">{tr('{0} de {1}', cursor + 1, n)}</div>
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
                  {it.subtitle && <div className="text-[13.5px] text-muted truncate">{it.subtitle}</div>}
                </div>
                {playing && <Icon name="play_arrow" size={20} style={{ color: 'var(--c-accent)' }} />}
              </div>
            );
          })}
        </div>
        <div className="mt-auto pt-3 text-[13.5px] text-[var(--c-dim)]">{gs.length ? tr('OK muda · esquerda: países e categorias · Voltar fecha') : tr('OK muda · cima/baixo escolhe · Voltar ou direita fecha')}</div>
      </div>
    </div>
  );
}
