import { beforeEach, describe, expect, it } from 'vitest';
import { activeAi, checkKey, cleanKey, detectKind, getKey, loadVault, maskKey, placeKey, resetVaultCache, setKey, setPreferredAi } from './apiKeys';
import { resetKeyCache } from './secretStore';
import { loadSubtitleSettings, saveSubtitleSettings } from '../subtitles/online';
import { loadContentSettings } from './contentLang';

const mem = new Map<string, string>();
beforeEach(() => {
  mem.clear();
  resetKeyCache();
  resetVaultCache();
  (globalThis as unknown as { localStorage: Storage }).localStorage = {
    getItem: (k: string) => mem.get(k) ?? null,
    setItem: (k: string, v: string) => void mem.set(k, v),
    removeItem: (k: string) => void mem.delete(k),
  } as Storage;
});

const GEMINI = 'AIzaSyA1234567890abcdefghijklmnopqrstu';
const GROQ = 'gsk_abcdefghijklmnopqrstuvwxyz0123456789';
const TMDB = '0123456789abcdef0123456789abcdef';

const reply = (status: number, body = '{}') => ({ status, bytes: async () => new TextEncoder().encode(body) });

describe('apiKeys', () => {
  it('reconhece o serviço pela forma e limpa o que vem colado', () => {
    expect(detectKind(GEMINI)).toBe('gemini');
    expect(detectKind(` "Bearer ${GROQ}" `)).toBe('groq');
    expect(detectKind(TMDB)).toBe('tmdb');
    expect(detectKind('eyJhbGciOiJIUzI1NiJ9.eyJhdWQiOiJ4In0.abc_DEF-123')).toBe('tmdb');
    expect(detectKind('Xy12AbCdEf')).toBeNull();
    expect(cleanKey('api_key= abc 123 ')).toBe('abc123');
    expect(maskKey(GROQ)).toBe('•••• 6789');
  });

  it('muda as chaves antigas em claro para o cofre cifrado', () => {
    mem.set('giptv.subtitles', JSON.stringify({ opensubtitles: 'os1', subdl: 'sd1', aiEngine: 'gemini', aiKey: GROQ, langs: ['pt-pt'], auto: false }));
    mem.set('giptv.content', JSON.stringify({ lang: 'en-US', tmdbKey: TMDB }));
    const v = loadVault();
    expect(v.keys).toEqual({ opensubtitles: 'os1', subdl: 'sd1', groq: GROQ, tmdb: TMDB });
    for (const k of ['giptv.subtitles', 'giptv.content']) {
      for (const secret of ['os1', 'sd1', GROQ, TMDB]) expect(mem.get(k)).not.toContain(secret);
    }
    expect(mem.get('giptv.keys')).toMatch(/^enc1:/);
    // Quem usa as chaves continua a vê-las; línguas e preferências ficam.
    const s = loadSubtitleSettings();
    expect(s.aiKey).toBe(GROQ);
    expect(s.aiEngine).toBe('groq');
    expect(s.auto).toBe(false);
    expect(loadContentSettings()).toEqual({ lang: 'en-US', tmdbKey: TMDB });
  });

  it('gravar línguas não mexe nas chaves', () => {
    setKey('subdl', 'sd9');
    saveSubtitleSettings({ ...loadSubtitleSettings(), subdl: '', langs: ['en'] });
    expect(getKey('subdl')).toBe('sd9');
  });

  it('usa a outra IA se a preferida não tiver chave ou for recusada', async () => {
    expect(activeAi()).toBeNull();
    setKey('groq', GROQ);
    expect(activeAi()?.kind).toBe('groq');
    setKey('gemini', GEMINI);
    expect(activeAi()?.kind).toBe('gemini');
    await checkKey('gemini', async () => reply(400));
    expect(loadVault().checks.gemini?.ok).toBe(false);
    expect(activeAi()?.kind).toBe('groq');
    setPreferredAi('groq');
    expect(activeAi()?.kind).toBe('groq');
  });

  it('chave sem forma conhecida: experimenta OpenSubtitles e depois SubDL', async () => {
    const seen: string[] = [];
    const r = await placeKey('Xy12AbCdEf', async (url) => {
      seen.push(url);
      return url.includes('opensubtitles') ? reply(401) : reply(200, '{"status":true}');
    });
    expect(r).toEqual({ kind: 'subdl', ok: true });
    expect(seen.length).toBe(2);
    expect(getKey('subdl')).toBe('Xy12AbCdEf');
    expect(getKey('opensubtitles')).toBe('');
  });

  it('SubDL com chave má responde 200 com erro', async () => {
    const r = await placeKey('k', async () => reply(200, '{"status":false,"error":"invalid api key"}'), 'subdl');
    expect(r).toEqual({ kind: 'subdl', ok: false });
  });

  it('sem rede guarda na mesma e marca como por confirmar', async () => {
    const r = await placeKey(GEMINI, async () => {
      throw new Error('offline');
    });
    expect(r).toEqual({ kind: 'gemini', ok: undefined });
    expect(getKey('gemini')).toBe(GEMINI);
  });
});
