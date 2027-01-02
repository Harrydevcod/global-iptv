import { describe, expect, it } from 'vitest';
import { monogram } from './ChannelLogo';

describe('iniciais dos canais sem logótipo', () => {
  it('usa a sigla e o número', () => {
    expect(monogram('RTP 1')).toBe('RTP1');
    expect(monogram('RTP África')).toBe('RTP');
    expect(monogram('TCV')).toBe('TCV');
  });
  it('usa as iniciais e ignora a qualidade', () => {
    expect(monogram('Record CV')).toBe('RC');
    expect(monogram('Sport TV 1 HD')).toBe('ST1');
    expect(monogram('Eleven 1 4K')).toBe('E1');
  });
  it('tira o prefixo do país', () => {
    expect(monogram('PT | SIC Notícias')).toBe('SIC');
  });
});
