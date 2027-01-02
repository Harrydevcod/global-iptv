import { describe, expect, it } from 'vitest';
import { cleanSubLangs, preferredTextTrack, toggleSubLang } from './prefs';

const t = (id: number, lang: string | undefined, label: string) => ({ id, lang, label });

describe('línguas preferidas das legendas', () => {
  it('escolhe a 1.ª preferida que existir', () => {
    const tracks = [t(0, 'eng', 'Inglês'), t(1, 'por', 'Português'), t(2, 'spa', 'Espanhol')];
    expect(preferredTextTrack(tracks, ['pt-pt', 'en'])).toBe(1);
    expect(preferredTextTrack(tracks, ['fr', 'es'])).toBe(2);
    expect(preferredTextTrack(tracks, ['fr'])).toBe(-1);
  });
  it('separa Portugal e Brasil', () => {
    const tracks = [t(0, 'pt-BR', 'Português'), t(1, 'en', 'English')];
    expect(preferredTextTrack(tracks, ['pt-pt', 'en'])).toBe(1);
    expect(preferredTextTrack(tracks, ['pt-br'])).toBe(0);
    expect(preferredTextTrack([t(0, undefined, 'Portuguese (Brazil)')], ['pt-pt'])).toBe(-1);
    expect(preferredTextTrack([t(0, undefined, 'Portuguese')], ['pt-pt'])).toBe(0);
  });
  it('no máximo 3, sem repetidos', () => {
    expect(cleanSubLangs(['en', 'en', 'xx', 'fr', 'es', 'it'])).toEqual(['en', 'fr', 'es']);
    expect(cleanSubLangs(undefined)).toEqual(['pt-pt', 'pt-br', 'en']);
    expect(toggleSubLang(['en', 'fr', 'es'], 'it')).toEqual(['en', 'fr', 'es']);
    expect(toggleSubLang(['en', 'fr'], 'en')).toEqual(['fr']);
  });
});
