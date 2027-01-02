// Controlo parental (lib/core/parental.dart): PIN de 4 dígitos e grupos
// bloqueados. Grupos com nome adulto ficam bloqueados por defeito quando há
// PIN; depois de o introduzir ficam abertos até a app fechar.
import { looksAdult } from './search';

type Store = Pick<Storage, 'getItem' | 'setItem'>;
const KEY = 'giptv.parental';

export class ParentalControl {
  private pin: string | null = null;
  private locked = new Set<string>();
  private allowed = new Set<string>();
  private unlocked = false;
  private listeners = new Set<() => void>();

  constructor(private readonly storage: Store = localStorage) {
    try {
      const d = JSON.parse(storage.getItem(KEY) ?? '{}');
      if (typeof d.pin === 'string' && /^\d{4}$/.test(d.pin)) this.pin = d.pin;
      if (Array.isArray(d.locked)) this.locked = new Set(d.locked.filter((x: unknown) => typeof x === 'string'));
      if (Array.isArray(d.allowed)) this.allowed = new Set(d.allowed.filter((x: unknown) => typeof x === 'string'));
    } catch {
      // ilegível: sem PIN
    }
  }

  get hasPin(): boolean {
    return this.pin !== null;
  }

  get sessionUnlocked(): boolean {
    return this.unlocked;
  }

  isLocked(groupId: string, groupName: string): boolean {
    if (!this.pin) return false;
    if (this.locked.has(groupId)) return true;
    return looksAdult(groupName) && !this.allowed.has(groupId);
  }

  /** Esconder agora (bloqueado e ainda não desbloqueado nesta sessão). */
  hides(groupId: string, groupName: string): boolean {
    return !this.unlocked && this.isLocked(groupId, groupName);
  }

  setLocked(groupId: string, groupName: string, locked: boolean): void {
    if (locked) {
      this.locked.add(groupId);
      this.allowed.delete(groupId);
    } else {
      this.locked.delete(groupId);
      if (looksAdult(groupName)) this.allowed.add(groupId);
    }
    this.save();
  }

  check(pin: string): boolean {
    return this.pin !== null && pin === this.pin;
  }

  unlock(pin: string): boolean {
    if (!this.check(pin)) return false;
    this.unlocked = true;
    this.notify();
    return true;
  }

  lockAgain(): void {
    this.unlocked = false;
    this.notify();
  }

  setPin(pin: string): void {
    if (!/^\d{4}$/.test(pin)) throw new Error('O PIN tem 4 algarismos.');
    this.pin = pin;
    this.unlocked = false;
    this.save();
  }

  removePin(): void {
    this.pin = null;
    this.unlocked = false;
    this.save();
  }

  subscribe(fn: () => void): () => void {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  private save(): void {
    try {
      this.storage.setItem(KEY, JSON.stringify({ pin: this.pin, locked: [...this.locked], allowed: [...this.allowed] }));
    } catch {
      // segue
    }
    this.notify();
  }

  private notify(): void {
    this.listeners.forEach((f) => f());
  }
}
