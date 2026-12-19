// Perfis da família (lib/core/profiles.dart): favoritos, recentes e
// "continuar a ver" são de cada perfil; o perfil Crianças só vê grupos
// infantis. O 1.º perfil usa a chave da conta (mantém os dados de antes).
import { tr } from '../i18n';

type Store = Pick<Storage, 'getItem' | 'setItem'>;
const KEY = 'giptv.profiles';

export interface Profile {
  id: string;
  name: string;
  color: string;
  kids: boolean;
}

export const profileColors = ['#a77cff', '#ff9800', '#26a69a', '#ef5350', '#42a5f5', '#ec407a'];

export class ProfileStore {
  private list: Profile[];
  private activeId = 'p1';
  /** Escolhido nesta sessão (não volta a perguntar "Quem está a ver?"). */
  private chosen = false;
  private listeners = new Set<() => void>();

  constructor(private readonly storage: Store = localStorage) {
    const first: Profile = { id: 'p1', name: tr('Perfil {0}', 1), color: profileColors[0], kids: false };
    this.list = [first];
    try {
      const d = JSON.parse(storage.getItem(KEY) ?? '{}');
      const ps: Profile[] = Array.isArray(d.profiles)
        ? d.profiles.filter((p: Profile) => p && typeof p.id === 'string' && typeof p.name === 'string').map((p: Profile) => ({ id: p.id, name: p.name, color: p.color || profileColors[0], kids: !!p.kids }))
        : [];
      if (ps.length) this.list = ps;
      if (this.list.some((p) => p.id === d.active)) this.activeId = d.active;
    } catch {
      // ilegível: só o perfil 1
    }
  }

  get profiles(): Profile[] {
    return this.list;
  }

  get active(): Profile {
    return this.list.find((p) => p.id === this.activeId) ?? this.list[0];
  }

  /** Perguntar "Quem está a ver?" ao abrir (só com mais de um perfil). */
  get shouldAsk(): boolean {
    return this.list.length > 1 && !this.chosen;
  }

  /** Chave dos dados (favoritos, progresso) do perfil ativo para esta conta. */
  scoped(accountKey: string): string {
    const id = this.active.id;
    return id === this.list[0].id ? accountKey : `${accountKey}#${id}`;
  }

  choose(id: string): void {
    if (!this.list.some((p) => p.id === id)) return;
    this.activeId = id;
    this.chosen = true;
    this.save();
  }

  add(name: string, kids: boolean): Profile {
    let n = this.list.length + 1;
    while (this.list.some((p) => p.id === `p${n}`)) n++;
    const p: Profile = { id: `p${n}`, name: name.trim() || (kids ? tr('Crianças') : tr('Perfil {0}', n)), color: profileColors[(n - 1) % profileColors.length], kids };
    this.list = [...this.list, p];
    this.save();
    return p;
  }

  /** Remove o perfil; [forget] recebe a chave de dados do perfil para a apagar. */
  remove(id: string, forget?: (scopedKey: (accountKey: string) => string) => void): void {
    if (this.list.length <= 1 || id === this.list[0].id) return;
    this.list = this.list.filter((p) => p.id !== id);
    if (this.activeId === id) this.activeId = this.list[0].id;
    forget?.((accountKey) => `${accountKey}#${id}`);
    this.save();
  }

  subscribe(fn: () => void): () => void {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  private save(): void {
    try {
      this.storage.setItem(KEY, JSON.stringify({ profiles: this.list, active: this.activeId }));
    } catch {
      // segue
    }
    this.listeners.forEach((f) => f());
  }
}
