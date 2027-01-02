import { describe, expect, it } from 'vitest';
import { ParentalControl } from './parental';
import { ProfileStore } from './profiles';

const mem = () => {
  const m = new Map<string, string>();
  return { getItem: (k: string) => m.get(k) ?? null, setItem: (k: string, v: string) => void m.set(k, v) };
};

describe('controlo parental e perfis', () => {
  it('sem PIN nada fica bloqueado; com PIN os adultos ficam até desbloquear', () => {
    const s = mem();
    const p = new ParentalControl(s);
    expect(p.hides('9', 'XXX Adultos')).toBe(false);
    p.setPin('1234');
    expect(p.hides('9', 'XXX Adultos')).toBe(true);
    expect(p.hides('1', 'Desporto')).toBe(false);
    expect(p.unlock('0000')).toBe(false);
    expect(p.unlock('1234')).toBe(true);
    expect(p.hides('9', 'XXX Adultos')).toBe(false);
    const again = new ParentalControl(s);
    expect(again.hides('9', 'XXX Adultos')).toBe(true);
    again.setLocked('1', 'Desporto', true);
    expect(again.hides('1', 'Desporto')).toBe(true);
    again.setLocked('9', 'XXX Adultos', false);
    expect(again.hides('9', 'XXX Adultos')).toBe(false);
  });

  it('perfis: o primeiro usa a chave da conta, os outros têm a sua', () => {
    const s = mem();
    const ps = new ProfileStore(s);
    expect(ps.scoped('conta')).toBe('conta');
    expect(ps.shouldAsk).toBe(false);
    const kids = ps.add('', true);
    expect(kids.name).toBe('Crianças');
    const again = new ProfileStore(s);
    expect(again.shouldAsk).toBe(true);
    again.choose(kids.id);
    expect(again.scoped('conta')).toBe('conta#' + kids.id);
    expect(again.active.kids).toBe(true);
    again.remove(kids.id);
    expect(again.active.id).toBe('p1');
  });
});
