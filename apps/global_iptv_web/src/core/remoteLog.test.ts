import { describe, expect, it } from 'vitest';
import { cleanText, normalizeHost } from './remoteLogText';

describe('remoteLog', () => {
  it('tira endereços com conta e deixa o ficheiro do stack', () => {
    const s = cleanText('falhou http://srv.tv:8080/live/joao/segredo/1.ts em file:///opt/app/app.js:12:34 password=abc');
    expect(s).not.toContain('joao');
    expect(s).not.toContain('segredo');
    expect(s).not.toContain('abc');
    expect(s).toContain('app.js:12:34');
  });
  it('normaliza o IP do PC', () => {
    expect(normalizeHost('192.168.2.250')).toBe('192.168.2.250:9100');
    expect(normalizeHost('http://192.168.2.250:9200/')).toBe('192.168.2.250:9200');
    expect(normalizeHost(' ')).toBe('');
  });
});
