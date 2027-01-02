import { describe, expect, it } from 'vitest';
import { accountExpiry, daysLeft, shouldWarn } from './expiry';

const memory = () => {
  const m = new Map<string, string>();
  return { getItem: (k: string) => m.get(k) ?? null, setItem: (k: string, v: string) => void m.set(k, v) };
};
const D = 86400000;

describe('aviso de conta a terminar', () => {
  it('conta os dias e avisa só nos últimos 7', () => {
    expect(daysLeft(null)).toBeNull();
    expect(daysLeft(1000 + 3 * D, 1000)).toBe(3);
    expect(daysLeft(1000 + 2.2 * D, 1000)).toBe(3);
    expect(daysLeft(500, 1000)).toBe(-1);
    expect(shouldWarn(8)).toBe(false);
    expect(shouldWarn(7)).toBe(true);
    expect(shouldWarn(-1)).toBe(true);
    expect(shouldWarn(null)).toBe(false);
  });

  it('pede ao servidor no máximo a cada 12 h', async () => {
    const s = memory();
    let calls = 0;
    const client = { accountKey: 'a', login: async () => (calls++, { status: 'Active', expiresAt: new Date(5 * D), maxConnections: 1 }) };
    expect(await accountExpiry(client, s, 0)).toBe(5 * D);
    expect(await accountExpiry(client, s, 3600000)).toBe(5 * D);
    expect(calls).toBe(1);
    await accountExpiry(client, s, 13 * 3600000);
    expect(calls).toBe(2);
  });
});
