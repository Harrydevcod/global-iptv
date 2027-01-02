import { describe, expect, it } from 'vitest';
import { cueAt, decodeSubtitle, matchScore, parseSubtitles } from './parse';

describe('legendas em ficheiro', () => {
  it('lê SRT com BOM, \\r\\n e etiquetas', () => {
    const srt = '\uFEFF1\r\n00:00:01,500 --> 00:00:03,000\r\n<i>Olá</i>\r\nmundo\r\n\r\n2\r\n00:01:02,000 --> 00:01:04,250\r\nAdeus\r\n';
    const c = parseSubtitles(srt);
    expect(c).toEqual([
      { start: 1500, end: 3000, text: 'Olá\nmundo' },
      { start: 62000, end: 64250, text: 'Adeus' },
    ]);
    expect(cueAt(c, 2000)).toBe('Olá\nmundo');
    expect(cueAt(c, 5000)).toBeNull();
    expect(cueAt(c, 63000)).toBe('Adeus');
  });

  it('lê WebVTT sem horas e com definições', () => {
    const c = parseSubtitles('WEBVTT\n\n00:05.000 --> 00:07.000 align:start\nUm\n\nnota\n00:08.000 --> 00:09.000\nDois');
    expect(c.map((x) => [x.start, x.text])).toEqual([[5000, 'Um'], [8000, 'Dois']]);
  });

  it('acentos em Windows-1252 também ficam certos', () => {
    expect(decodeSubtitle(new Uint8Array([0x41, 0xe7, 0xe3, 0x6f]))).toBe('Ação');
    expect(decodeSubtitle(new TextEncoder().encode('Ação'))).toBe('Ação');
  });

  it('ordena pelo nome do filme', () => {
    expect(matchScore('Filmes/Fogo.Lento.2010.PT.srt', 'Fogo Lento (2010)')).toBe(1);
    expect(matchScore('outra/coisa.srt', 'Fogo Lento')).toBe(0);
  });
});
