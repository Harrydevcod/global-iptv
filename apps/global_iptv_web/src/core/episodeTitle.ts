import { tr } from '../i18n';

/** Nome do episódio sem o nome da série à frente ("Série - T1E2" → "Episódio 2"). */
export function episodeTitle(name: string, series: string, number: number): string {
  let t = name.trim();
  const s = series.trim();
  if (s && t.toLowerCase().startsWith(s.toLowerCase())) t = t.slice(s.length);
  t = t.replace(/^[\s\-–—:|.]+/, '').trim();
  // Só o código (T1E2, S01E02, 1x02): fica "Episódio 2".
  if (!t || /^((T|S)\d{1,2}\s*E\d{1,3}|\d{1,2}x\d{1,3})$/i.test(t)) return tr('Episódio {0}', number);
  return t.replace(/^((T|S)\d{1,2}\s*E\d{1,3})[\s\-–—:|.]+/i, '').trim() || tr('Episódio {0}', number);
}
