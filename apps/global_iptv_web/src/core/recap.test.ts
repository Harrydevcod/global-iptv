import { describe, expect, it } from 'vitest';
import { recapMessages } from './recap';

describe('resumo com IA', () => {
  it('só leva os episódios vistos e pede para não contar o resto', () => {
    const m = recapMessages({
      series: { id: '1', name: 'Morabeza', year: 2021 } as never,
      watched: [{ name: 'Morabeza - T1E1', episode: 1, plot: 'A chegada à Praia.' }, { name: 'Morabeza - T1E2', episode: 2, plot: '' }],
      upTo: 'T1 E2',
      language: 'português de Portugal',
    });
    expect(m[0].content).toContain('NUNCA');
    expect(m[0].content).toContain('português de Portugal');
    expect(m[1].content).toContain('Parou em: T1 E2');
    expect(m[1].content).toContain('A chegada à Praia.');
  });
});
