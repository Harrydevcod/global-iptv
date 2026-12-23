import { describe, expect, it } from 'vitest';
import { ReminderStore, type Reminder } from './reminders';
import type { Channel } from './xtream';

const ch = (id: string): Channel => ({ id, num: 1, name: `Canal ${id}`, logo: '', categoryId: '', epgId: '', catchup: false });

describe('lembretes', () => {
  it('liga, desliga e guarda', () => {
    let stored: unknown = null;
    const s = new ReminderStore(() => stored, (v) => (stored = JSON.parse(JSON.stringify(v))));
    const r: Reminder = { account: 'a', channel: ch('1'), title: 'Jogo', start: 1_000_000 };
    expect(s.toggle(r)).toBe(true);
    expect(s.has('a', ch('1'), 1_000_000)).toBe(true);
    expect(new ReminderStore(() => stored, () => undefined).all()).toHaveLength(1);
    expect(s.toggle(r)).toBe(false);
    expect(s.all()).toHaveLength(0);
  });

  it('avisa 1 min antes, até 10 min depois, e apaga os antigos', () => {
    const s = new ReminderStore(() => null, () => undefined);
    const t0 = 10_000_000;
    s.toggle({ account: 'a', channel: ch('1'), title: 'Antigo', start: t0 - 11 * 60_000 });
    s.toggle({ account: 'a', channel: ch('2'), title: 'Agora', start: t0 + 30_000 });
    s.toggle({ account: 'a', channel: ch('3'), title: 'Depois', start: t0 + 5 * 60_000 });
    const due = s.takeDue(t0);
    expect(due.map((r) => r.title)).toEqual(['Agora']);
    expect(s.all().map((r) => r.title)).toEqual(['Depois']);
  });

  it('ignora dados estragados', () => {
    const s = new ReminderStore(() => [{ nada: 1 }, 'x'], () => undefined);
    expect(s.all()).toEqual([]);
  });
});
