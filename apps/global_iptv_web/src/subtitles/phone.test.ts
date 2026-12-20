import { describe, expect, it } from 'vitest';
import { gcm } from '@noble/ciphers/aes';
import { b64u } from '../core/phoneLogin';
import { parsePhoneKeys, parsePhoneSubtitle } from './phone';

const key = new Uint8Array(32).fill(7);
function seal(obj: unknown) {
  const iv = new Uint8Array(12).fill(1);
  return { iv: b64u(iv), ct: b64u(gcm(key, iv).encrypt(new TextEncoder().encode(JSON.stringify(obj)))) };
}

describe('dados do telemóvel', () => {
  it('legenda .srt enviada em base64', () => {
    const data = btoa('1\n00:00:01,000 --> 00:00:02,000\nOlá\n'.replace('á', 'a'));
    const doc = parsePhoneSubtitle(key, seal({ kind: 'sub', name: 'filme.srt', data }));
    expect(doc?.cues[0].text).toBe('Ola');
    expect(parsePhoneSubtitle(key, seal({ kind: 'keys' }))).toBeNull();
    expect(parsePhoneSubtitle(key, seal({ kind: 'sub', name: 'x.srt', data: btoa('lixo') }))).toBeNull();
  });

  it('chaves: só as preenchidas, motor válido', () => {
    expect(parsePhoneKeys(key, seal({ kind: 'keys', opensubtitles: ' abc ', subdl: '', aiKey: 'k', aiEngine: 'groq' }))).toEqual({ opensubtitles: 'abc', aiKey: 'k', aiEngine: 'groq' });
    expect(parsePhoneKeys(key, seal({ kind: 'keys', opensubtitles: '', subdl: '', aiKey: '' }))).toBeNull();
  });
});
