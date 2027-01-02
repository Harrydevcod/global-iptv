import { describe, expect, it } from 'vitest';
import { isNight } from './night';

describe('modo noite', () => {
  it('automático das 19h às 7h', () => {
    expect(isNight('auto', new Date(2026, 0, 1, 22))).toBe(true);
    expect(isNight('auto', new Date(2026, 0, 1, 6, 59))).toBe(true);
    expect(isNight('auto', new Date(2026, 0, 1, 7))).toBe(false);
    expect(isNight('auto', new Date(2026, 0, 1, 18, 59))).toBe(false);
    expect(isNight('on', new Date(2026, 0, 1, 12))).toBe(true);
    expect(isNight('off', new Date(2026, 0, 1, 23))).toBe(false);
  });
});
