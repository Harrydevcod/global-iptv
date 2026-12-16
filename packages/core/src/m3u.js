/**
 * Extrai entradas básicas de uma lista M3U sem aceder à rede.
 * Uma entrada contém o título do EXTINF e o endereço na linha seguinte.
 * @param {string} text
 * @returns {Array<{ title: string, url: string }>}
 */
export function parseM3u(text) {
  if (typeof text !== 'string') throw new TypeError('A lista deve ser texto.');
  const entries = [];
  let title = null;
  for (const rawLine of text.replace(/^\uFEFF/, '').split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line) continue;
    if (line.startsWith('#EXTINF:')) {
      let comma = -1;
      let quoted = false;
      for (let i = 8; i < line.length; i++) {
        if (line[i] === '"') quoted = !quoted;
        else if (line[i] === ',' && !quoted) { comma = i; break; }
      }
      title = comma === -1 ? '' : line.slice(comma + 1).trim();
    } else if (!line.startsWith('#')) {
      if (title !== null) entries.push({ title, url: line });
      title = null;
    }
  }
  return entries;
}
