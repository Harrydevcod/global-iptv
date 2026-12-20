// Nome legível de uma faixa a partir do código de língua (ISO 639-1/2).
// O Chromium 68 das TVs não tem Intl.DisplayNames, por isso vai uma tabela curta.
import { lang, tr } from '../i18n';

const names: Record<string, [string, string]> = {
  pt: ['Português', 'Portuguese'], por: ['Português', 'Portuguese'],
  en: ['Inglês', 'English'], eng: ['Inglês', 'English'],
  es: ['Espanhol', 'Spanish'], spa: ['Espanhol', 'Spanish'],
  fr: ['Francês', 'French'], fra: ['Francês', 'French'], fre: ['Francês', 'French'],
  de: ['Alemão', 'German'], deu: ['Alemão', 'German'], ger: ['Alemão', 'German'],
  it: ['Italiano', 'Italian'], ita: ['Italiano', 'Italian'],
  ar: ['Árabe', 'Arabic'], ara: ['Árabe', 'Arabic'],
  ru: ['Russo', 'Russian'], rus: ['Russo', 'Russian'],
  tr: ['Turco', 'Turkish'], tur: ['Turco', 'Turkish'],
  nl: ['Neerlandês', 'Dutch'], nld: ['Neerlandês', 'Dutch'], dut: ['Neerlandês', 'Dutch'],
  pl: ['Polaco', 'Polish'], pol: ['Polaco', 'Polish'],
  ja: ['Japonês', 'Japanese'], jpn: ['Japonês', 'Japanese'],
  ko: ['Coreano', 'Korean'], kor: ['Coreano', 'Korean'],
  zh: ['Chinês', 'Chinese'], zho: ['Chinês', 'Chinese'], chi: ['Chinês', 'Chinese'],
  hi: ['Hindi', 'Hindi'], hin: ['Hindi', 'Hindi'],
  el: ['Grego', 'Greek'], ell: ['Grego', 'Greek'], gre: ['Grego', 'Greek'],
  ro: ['Romeno', 'Romanian'], ron: ['Romeno', 'Romanian'], rum: ['Romeno', 'Romanian'],
  sv: ['Sueco', 'Swedish'], swe: ['Sueco', 'Swedish'],
  he: ['Hebraico', 'Hebrew'], heb: ['Hebraico', 'Hebrew'],
  fa: ['Persa', 'Persian'], per: ['Persa', 'Persian'], fas: ['Persa', 'Persian'],
};

/** Código de 2 letras (pt, en…) a partir de um código ISO ou de um nome ("Portuguese"). */
export function baseLanguage(code: string | undefined | null): string {
  const raw = (code ?? '').trim().toLowerCase();
  if (!raw) return '';
  const c = raw.split(/[-_ ]/)[0];
  const n = names[c];
  if (n) return Object.keys(names).find((k) => k.length === 2 && names[k][1] === n[1]) ?? c;
  for (const k of Object.keys(names)) {
    if (k.length !== 2) continue;
    const [pt, en] = names[k];
    if (raw.startsWith(pt.toLowerCase()) || raw.startsWith(en.toLowerCase())) return k;
  }
  if (raw.startsWith('portugu')) return 'pt';
  return '';
}

export function languageName(code: string | undefined | null): string {
  const c = (code ?? '').trim().toLowerCase().split(/[-_]/)[0];
  const n = names[c];
  if (n) return lang() === 'en' ? n[1] : n[0];
  return c && c !== 'und' ? c.toUpperCase() : '';
}

/** "Português · 5.1" ou "Faixa 2". */
export function trackLabel(index: number, language?: string, extra?: string): string {
  const base = languageName(language) || tr('Faixa {0}', index + 1);
  return extra ? `${base} · ${extra}` : base;
}

export function channelsLabel(n: number | undefined): string {
  if (!n) return '';
  if (n === 1) return 'Mono';
  if (n === 2) return tr('Estéreo');
  if (n === 6) return '5.1';
  if (n === 8) return '7.1';
  return `${n} ch`;
}
