import type { Channel } from './xtream';
import { readSealed, writeSealed } from './secretStore';

// Lembretes do Guia de TV (como lib/core/reminders.dart): avisa quando o
// programa começa, com "Ver agora". Guardados cifrados (o canal de uma lista
// M3U leva o endereço, que pode ter a palavra-passe).

export interface Reminder {
  account: string;
  channel: Channel;
  title: string;
  /** Início em ms (UTC). */
  start: number;
}

const KEY = 'giptv.reminders';
export const MAX_REMINDERS = 50;
/** Depois do início ainda avisa durante 10 min. */
export const GRACE_MS = 10 * 60 * 1000;

export const reminderId = (r: Pick<Reminder, 'account' | 'channel' | 'start'>) => `${r.account}|${r.channel.id}|${r.start}`;

export class ReminderStore {
  private items: Reminder[] | null = null;
  private listeners = new Set<() => void>();

  constructor(
    private readonly read: () => unknown = () => readSealed<unknown>(KEY),
    private readonly write: (v: Reminder[]) => void = (v) => writeSealed(KEY, v),
  ) {}

  private load(): Reminder[] {
    if (this.items) return this.items;
    let list: Reminder[] = [];
    try {
      const raw = this.read();
      if (Array.isArray(raw)) {
        list = raw.filter(
          (r): r is Reminder =>
            !!r && typeof r === 'object' && typeof (r as Reminder).title === 'string' && typeof (r as Reminder).start === 'number' && typeof (r as Reminder).account === 'string' && !!(r as Reminder).channel?.id,
        );
      }
    } catch {
      // estragado: começa vazio
    }
    this.items = list;
    return list;
  }

  private save(list: Reminder[]): void {
    this.items = list.sort((a, b) => a.start - b.start);
    try {
      this.write(this.items);
    } catch {
      // sem espaço
    }
    this.listeners.forEach((l) => l());
  }

  subscribe(fn: () => void): () => void {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  all(): Reminder[] {
    return this.load().slice();
  }

  has(account: string, channel: Channel, start: number): boolean {
    const id = reminderId({ account, channel, start });
    return this.load().some((r) => reminderId(r) === id);
  }

  /** Liga/desliga; devolve true se ficou ligado. */
  toggle(r: Reminder): boolean {
    const id = reminderId(r);
    const list = this.load();
    const without = list.filter((x) => reminderId(x) !== id);
    const on = without.length === list.length;
    const next = on ? [...without, r] : without;
    next.sort((a, b) => a.start - b.start);
    this.save(next.slice(0, MAX_REMINDERS));
    return on;
  }

  /** Os que começam dentro de 1 min (ou começaram há pouco) saem da lista e são devolvidos; os antigos apagam-se. */
  takeDue(now: number): Reminder[] {
    const list = this.load();
    const due: Reminder[] = [];
    const keep: Reminder[] = [];
    for (const r of list) {
      if (now > r.start + GRACE_MS) continue;
      if (now >= r.start - 60_000) due.push(r);
      else keep.push(r);
    }
    if (keep.length !== list.length) this.save(keep);
    return due;
  }
}

export const reminders = new ReminderStore();
