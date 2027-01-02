import { describe, expect, it } from 'vitest';
import { categoryCountry, categoryGenre, cleanCategoryName, compareCountries } from './categories';

describe('categorias', () => {
  it('país pelo código, nome ou bandeira', () => {
    expect(categoryCountry('|PT| Desporto').name).toBe('Portugal');
    expect(categoryCountry('[BR] Filmes').name).toBe('Brasil');
    expect(categoryCountry('UK ┃ Sport').name).toBe('Reino Unido');
    expect(categoryCountry('AR | MBC').name).toBe('Mundo árabe');
    expect(categoryCountry('Desporto Portugal').name).toBe('Portugal');
    expect(categoryCountry('🇨🇻 Nacionais').name).toBe('Cabo Verde');
    expect(categoryCountry('Variedades').name).toBe('Outros');
  });
  it('nome sem código', () => {
    expect(cleanCategoryName('|PT| Desporto')).toBe('Desporto');
    expect(cleanCategoryName('PT: Notícias')).toBe('Notícias');
    expect(cleanCategoryName('Notícias')).toBe('Notícias');
  });
  it('tipo de conteúdo', () => {
    expect(categoryGenre('|PT| Desporto')).toBe('sports');
    expect(categoryGenre('PT | Notícias')).toBe('news');
    expect(categoryGenre('XXX Adultos')).toBe('adult');
    expect(categoryGenre('Kids | Infantil')).toBe('kids');
  });
  it('lusófonos primeiro, CV antes de PT, Outros no fim', () => {
    const names = ['FR | Info', 'Outra', 'PT | RTP', 'CV | TCV', 'BR | Globo'].map(categoryCountry);
    expect(names.sort(compareCountries).map((c) => c.code)).toEqual(['CV', 'PT', 'BR', 'FR', '']);
  });
});
