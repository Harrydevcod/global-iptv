import { describe, expect, it } from 'vitest';
import { episodeTitle } from './episodeTitle';

describe('nome do episódio', () => {
  it('tira o nome da série e o código', () => {
    expect(episodeTitle('Caminho de Pedra — a série - T1E1', 'Caminho de Pedra — a série', 1)).toBe('Episódio 1');
    expect(episodeTitle('Dark S01E02 - Mentiras', 'Dark', 2)).toBe('Mentiras');
    expect(episodeTitle('O Piloto', 'Lost', 1)).toBe('O Piloto');
    expect(episodeTitle('Lost', 'Lost', 3)).toBe('Episódio 3');
  });
});
