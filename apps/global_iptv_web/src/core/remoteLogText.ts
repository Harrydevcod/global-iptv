// Partes puras do registo para o PC (testáveis sem o leitor).
export const cleanText = (s: string): string =>
  s
    .replace(/[a-z][a-z0-9+.-]*:\/\/[^\s"')]+/gi, (u) => {
      // Fica só o nome do ficheiro da app (para o stack), nunca servidor/conta.
      const m = /\/(app\.js|loader\.js|index\.html)(:\d+:\d+)?$/.exec(u);
      return m ? m[1] + (m[2] ?? '') : '[endereço]';
    })
    .replace(/(password|username|token)=\S+/gi, '$1=…')
    .slice(0, 2000);

/** Aceita "192.168.2.250", "192.168.2.250:9100" ou com http://. */
export function normalizeHost(v: string): string {
  const h = v.trim().replace(/^https?:\/\//i, '').replace(/\/.*$/, '');
  if (!h) return '';
  return /:\d+$/.test(h) ? h : `${h}:9100`;
}
