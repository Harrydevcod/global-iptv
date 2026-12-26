import { describe, expect, it } from 'vitest';
import { belowMinimum, parseOperator, pendingMessages } from './operatorConfig';

describe('operatorConfig', () => {
  const c = parseOperator({
    minVersion: '0.36.0',
    support: 'WhatsApp da empresa',
    messages: [
      { id: 'a', title: 'Manutenção', body: 'Sábado', level: 'warning' },
      { id: 'b', title: 'Só Android', platforms: ['android'] },
      { id: 'c', title: 'TV', platforms: ['tizen'], from: '2026-12-01T00:00:00Z', until: '2026-12-31T00:00:00Z' },
      { id: 'd', title: 'Antiga', until: '2026-01-01T00:00:00Z' },
      { id: '', title: 'sem id' },
      'lixo',
    ],
  });
  it('lê só o que é válido', () => {
    expect(c.messages.map((m) => m.id)).toEqual(['a', 'b', 'c', 'd']);
    expect(c.messages[0].warning).toBe(true);
    expect(c.support).toBe('WhatsApp da empresa');
  });
  it('filtra por plataforma, datas e vistas', () => {
    const now = Date.parse('2026-12-24T12:00:00Z');
    expect(pendingMessages(c, now, []).map((m) => m.id)).toEqual(['a', 'c']);
    expect(pendingMessages(c, now, ['a']).map((m) => m.id)).toEqual(['c']);
  });
  it('versão mínima', () => {
    expect(belowMinimum(c, '0.35.0')).toBe(true);
    expect(belowMinimum(c, '0.36.0')).toBe(false);
    expect(belowMinimum(parseOperator({ minVersion: '0.0.0' }), '0.1.0')).toBe(false);
    expect(parseOperator(null).messages).toEqual([]);
  });
});
