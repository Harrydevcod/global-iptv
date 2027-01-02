// "Continuar a ouvir": rádios e episódios ouvidos há pouco, por perfil
// (como "Continuar a ver"). Episódios acabados saem da lista.

export interface Listened {
  kind: 'radio' | 'podcast';
  url: string;
  title: string;
  /** Rádio: país; podcast: nome do programa. */
  subtitle: string;
  image: string;
  /** Rádio: id no diretório. Podcast: endereço do RSS. */
  ref: string;
  position?: number;
  duration?: number;
  at: number;
}

export const MAX_LISTENED = 12;
export const listeningKey = (profileId: string) => `giptv.listening.${profileId}`;

export function loadListening(profileId: string): Listened[] {
  try {
    const d = JSON.parse(localStorage.getItem(listeningKey(profileId)) ?? '[]') as unknown;
    if (!Array.isArray(d)) return [];
    return d.filter((x): x is Listened => !!x && (x.kind === 'radio' || x.kind === 'podcast') && typeof x.url === 'string' && typeof x.title === 'string' && /^https?:\/\//.test(x.url));
  } catch {
    return [];
  }
}

function save(profileId: string, list: Listened[]): void {
  try {
    localStorage.setItem(listeningKey(profileId), JSON.stringify(list.slice(0, MAX_LISTENED)));
  } catch {
    // sem espaço
  }
}

/** Põe no topo (ou atualiza a posição sem mudar a ordem, se keepOrder). */
export function recordListening(profileId: string, item: Omit<Listened, 'at'>, keepOrder = false, now = Date.now()): Listened[] {
  const list = loadListening(profileId);
  const i = list.findIndex((x) => x.url === item.url);
  const entry: Listened = { ...(i >= 0 ? list[i] : {}), ...item, at: now };
  let next: Listened[];
  if (keepOrder && i >= 0) {
    next = list.slice();
    next[i] = entry;
  } else next = [entry, ...list.filter((x) => x.url !== item.url)];
  save(profileId, next);
  return next;
}

export function removeListening(profileId: string, url: string): Listened[] {
  const next = loadListening(profileId).filter((x) => x.url !== url);
  save(profileId, next);
  return next;
}
