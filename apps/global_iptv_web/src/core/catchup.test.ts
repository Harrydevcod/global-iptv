import { describe, expect, it } from 'vitest';
import { archiveDaysOf, canCatchUp, serverOffsetFrom, timeshiftMinutes, timeshiftStart } from './catchup';

const p = (a: string, b: string) => ({ title: 'x', description: '', start: new Date(a), end: new Date(b) });

describe('ver de novo', () => {
  it('lê os dias de arquivo', () => {
    expect(archiveDaysOf({ tv_archive: 1, tv_archive_duration: '7' })).toBe(7);
    expect(archiveDaysOf({ tv_archive: 0, tv_archive_duration: '7' })).toBe(0);
    expect(archiveDaysOf({ tv_archive: '1', tv_archive_duration: '99' })).toBe(30);
  });
  it('só programas já terminados dentro do arquivo', () => {
    const now = new Date('2026-12-22T20:00:00Z');
    expect(canCatchUp(p('2026-12-22T18:00:00Z', '2026-12-22T19:00:00Z'), now, 3)).toBe(true);
    expect(canCatchUp(p('2026-12-22T19:30:00Z', '2026-12-22T20:30:00Z'), now, 3)).toBe(false);
    expect(canCatchUp(p('2026-12-10T18:00:00Z', '2026-12-10T19:00:00Z'), now, 3)).toBe(false);
    expect(canCatchUp(p('2026-12-22T18:00:00Z', '2026-12-22T19:00:00Z'), now, 0)).toBe(false);
  });
  it('fuso do servidor e formato do timeshift', () => {
    const off = serverOffsetFrom({ time_now: '2026-12-22 21:00:07', timestamp_now: String(Date.UTC(2026, 11, 22, 20, 0, 0) / 1000) });
    expect(off).toBe(60);
    expect(timeshiftStart(new Date('2026-12-22T18:30:00Z'), off)).toBe('2026-12-22:19-30');
    expect(timeshiftMinutes(p('2026-12-22T18:30:00Z', '2026-12-22T19:15:20Z'))).toBe(46);
    expect(serverOffsetFrom(null)).toBe(0);
  });
});
