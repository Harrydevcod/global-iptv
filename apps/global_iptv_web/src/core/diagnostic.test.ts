import { describe, expect, it } from 'vitest';
import { buildDiagnostic, DIAG_MAX } from './diagnostic';

const base = { version: '0.24.0', commit: 'abc1234', device: 'UN43TU700', engine: 'avplay', format: 'ts', quality: 'auto', latency: 'normal', lang: 'pt' };

describe('diagnóstico', () => {
  it('leva versão, TV e erros', () => {
    const t = buildDiagnostic({ ...base, errors: [{ t: 0, where: 'canal RTP 1', msg: 'O canal não abriu' }] });
    expect(t).toContain('0.24.0');
    expect(t).toContain('UN43TU700');
    expect(t).toContain('canal RTP 1: O canal não abriu');
  });
  it('cabe no código QR mesmo com muitos erros', () => {
    const errors = Array.from({ length: 100 }, (_, k) => ({ t: k, where: 'canal ' + k, msg: 'x'.repeat(200) }));
    const t = buildDiagnostic({ ...base, errors });
    expect(t.length).toBeLessThanOrEqual(DIAG_MAX + 2);
    expect(t.endsWith('…')).toBe(true);
  });
});
