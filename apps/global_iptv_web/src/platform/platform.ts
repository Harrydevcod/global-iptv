// Deteção da plataforma e teclas do comando (Samsung Tizen, LG webOS, PC).

declare global {
  interface Window {
    tizen?: {
      tvinputdevice?: { registerKey(name: string): void; getSupportedKeys(): { name: string; code: number }[] };
      application?: { getCurrentApplication(): { exit(): void } };
    };
    webapis?: { avplay?: unknown; productinfo?: { getModel?(): string; getFirmware?(): string } };
    PalmSystem?: unknown;
  }
}

export type PlatformName = 'tizen' | 'webos' | 'browser';

export const platform: PlatformName =
  typeof window !== 'undefined' && window.tizen ? 'tizen' : typeof window !== 'undefined' && window.PalmSystem ? 'webos' : 'browser';

export type Key =
  | 'up' | 'down' | 'left' | 'right' | 'ok' | 'back'
  | 'chUp' | 'chDown' | 'play' | 'pause' | 'playPause' | 'stop' | 'info' | 'guide' | 'red' | 'tools' | 'ff' | 'rew'
  | `digit${number}`;

// Códigos de tecla. Tizen: https://developer.samsung.com/smarttv/develop/guides/user-interaction/remote-control.html
const codes: Record<number, Key> = {
  37: 'left', 38: 'up', 39: 'right', 40: 'down', 13: 'ok',
  10009: 'back', 461: 'back', 8: 'back', 27: 'back',
  427: 'chUp', 428: 'chDown', 33: 'chUp', 34: 'chDown',
  415: 'play', 19: 'pause', 10252: 'playPause', 413: 'stop', 457: 'info', 458: 'guide', 403: 'red', 10135: 'tools', 417: 'ff', 412: 'rew',
};

export function keyOf(e: KeyboardEvent): Key | null {
  if (e.keyCode >= 48 && e.keyCode <= 57) return `digit${e.keyCode - 48}`;
  if (e.keyCode >= 96 && e.keyCode <= 105) return `digit${e.keyCode - 96}`;
  const k = codes[e.keyCode];
  if (k) return k;
  // No PC: PageUp/PageDown = CH±, i = Info, g = Guia.
  if (e.key === 'i') return 'info';
  if (e.key === 'g') return 'guide';
  return null;
}

/** Na Samsung, só as setas, OK e Voltar chegam à app sem registo. */
export function registerTvKeys(): void {
  const input = window.tizen?.tvinputdevice;
  if (!input) return;
  const wanted = ['ChannelUp', 'ChannelDown', 'MediaPlay', 'MediaPause', 'MediaPlayPause', 'MediaStop', 'Info', 'Guide', 'ColorF0Red', 'Tools', 'MediaFastForward', 'MediaRewind',
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
  for (const name of wanted) {
    try {
      input.registerKey(name);
    } catch {
      // Tecla que este modelo não tem.
    }
  }
}

export function exitApp(): void {
  try {
    if (window.tizen?.application) return window.tizen.application.getCurrentApplication().exit();
  } catch {
    // segue
  }
  window.close();
}

/** Modelo da TV (para os relatórios de teste). */
export function deviceLabel(): string {
  try {
    const p = window.webapis?.productinfo;
    if (p?.getModel) return `${p.getModel()} · ${p.getFirmware?.() ?? ''}`.trim();
  } catch {
    // segue
  }
  return navigator.userAgent.replace(/^Mozilla\/5\.0 /, '').slice(0, 80);
}

/** No PC, os pedidos passam pelo servidor de desenvolvimento (CORS). */
export const wrapUrl = (url: string): string =>
  import.meta.env.DEV && platform === 'browser' ? `/__proxy?url=${encodeURIComponent(url)}` : url;

/**
 * Formato pedido ao servidor para o direto. Na LG o .ts teria de ser
 * desmontado em JavaScript (a TV não aceita TS no MSE): pede HLS, que a TV
 * toca sozinha. Depois de uma falha volta ao formato escolhido.
 */
export function liveFormat<F extends string>(chosen: F, attempt = 0): F | 'm3u8' {
  return platform === 'webos' && attempt === 0 ? 'm3u8' : chosen;
}
