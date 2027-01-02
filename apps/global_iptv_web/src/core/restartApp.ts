// Abrir a versão nova sem a app ficar presa: na TV de 2020 recarregar com o
// vídeo ainda aberto (AVPlay ou pré-visualização HTML5) deixava o ecrã parado.
// Fecha o vídeo, mostra "A atualizar…", recarrega e, se a TV não recarregar,
// pede para fechar e voltar a abrir a app.
import { video } from '../player';
import { updater } from './appUpdate';

type Phase = 'restarting' | 'manual';
const subs = new Set<(p: Phase) => void>();

export const onRestartPhase = (f: (p: Phase) => void): (() => void) => {
  subs.add(f);
  return () => subs.delete(f);
};

export function restartApp(): void {
  subs.forEach((f) => f('restarting'));
  try {
    video.stopNow();
  } catch {
    // segue
  }
  // Dá tempo ao ecrã de mostrar o aviso e à TV de largar o vídeo.
  setTimeout(() => {
    try {
      const u = updater();
      if (u) u.restart();
      else location.reload();
    } catch {
      // cai no aviso abaixo
    }
  }, 600);
  // Se 8 s depois ainda estamos aqui, a TV não recarregou.
  setTimeout(() => subs.forEach((f) => f('manual')), 8000);
}
