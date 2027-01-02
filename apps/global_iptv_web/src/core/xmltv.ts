// Guia de TV externo em XMLTV (como a Smarters: "EPG externo"). O ficheiro
// pode ter centenas de MB, por isso é lido aos bocados: cada <programme>
// completo é tratado e esquecido, e só fica a janela de -24 h a +36 h.
import type { EpgProgram } from './epg';
import { normalizeForSearch } from './search';

/** [início ms, fim ms, título, descrição] — compacto para guardar no IndexedDB. */
export type XmltvRow = [number, number, string, string];

export interface XmltvData {
  /** Programas por id de canal do XMLTV, ordenados. */
  programs: Record<string, XmltvRow[]>;
  /** Nome normalizado → id de canal (para canais sem tvg-id). */
  names: Record<string, string>;
  at: number;
}

const ENTITIES: Record<string, string> = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'" };

export function decodeXml(s: string): string {
  return s
    .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, '$1')
    .replace(/&(#x[0-9a-f]+|#\d+|[a-z]+);/gi, (m, e: string) => {
      if (e[0] === '#') {
        const n = e[1] === 'x' || e[1] === 'X' ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10);
        return Number.isFinite(n) ? String.fromCharCode(n) : m;
      }
      return ENTITIES[e.toLowerCase()] ?? m;
    })
    .trim();
}

/** "20261222190000 +0100" → ms. */
export function parseXmltvTime(v: string): number | null {
  const m = /^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})?\s*([+-]\d{2}):?(\d{2})?/.exec(v.trim());
  if (!m) {
    const b = /^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})?$/.exec(v.trim());
    if (!b) return null;
    return Date.UTC(+b[1], +b[2] - 1, +b[3], +b[4], +b[5], +(b[6] ?? 0));
  }
  const utc = Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +(m[6] ?? 0));
  const sign = m[7][0] === '-' ? -1 : 1;
  const off = sign * (Math.abs(+m[7]) * 60 + +(m[8] ?? 0));
  return utc - off * 60000;
}

const attr = (tag: string, name: string) => {
  const m = new RegExp(`\\s${name}\\s*=\\s*"([^"]*)"`, 'i').exec(tag) ?? new RegExp(`\\s${name}\\s*=\\s*'([^']*)'`, 'i').exec(tag);
  return m ? decodeXml(m[1]) : '';
};
const inner = (block: string, tag: string) => {
  const m = new RegExp(`<${tag}\\b[^>]*>([\\s\\S]*?)</${tag}>`, 'i').exec(block);
  return m ? decodeXml(m[1]) : '';
};

const MAX_DESC = 280;

/** Leitor por partes: dê-lhe o texto aos bocados com push() e no fim chame done(). */
export class XmltvParser {
  private rest = '';
  private readonly programs: Record<string, XmltvRow[]> = {};
  private readonly names: Record<string, string> = {};
  count = 0;

  constructor(private readonly from: number, private readonly to: number) {}

  push(chunk: string): void {
    const text = this.rest + chunk;
    let pos = 0;
    for (;;) {
      const p = text.indexOf('<programme', pos);
      const c = text.indexOf('<channel', pos);
      const at = p < 0 ? c : c < 0 ? p : Math.min(p, c);
      if (at < 0) {
        // Guarda só a cauda (pode ter o início de uma etiqueta).
        pos = Math.max(pos, text.length - 12);
        break;
      }
      const isProg = at === p;
      const close = isProg ? '</programme>' : '</channel>';
      const end = text.indexOf(close, at);
      if (end < 0) {
        pos = at;
        break;
      }
      const block = text.slice(at, end + close.length);
      pos = end + close.length;
      if (isProg) this.programme(block);
      else this.channel(block);
    }
    this.rest = text.slice(pos);
  }

  private channel(block: string): void {
    const id = attr(block.slice(0, block.indexOf('>') + 1), 'id');
    if (!id) return;
    const re = /<display-name\b[^>]*>([\s\S]*?)<\/display-name>/gi;
    let m: RegExpExecArray | null;
    while ((m = re.exec(block))) {
      const n = normalizeForSearch(decodeXml(m[1]));
      if (n && !this.names[n]) this.names[n] = id;
    }
  }

  private programme(block: string): void {
    const head = block.slice(0, block.indexOf('>') + 1);
    const ch = attr(head, 'channel');
    const start = parseXmltvTime(attr(head, 'start'));
    const stop = parseXmltvTime(attr(head, 'stop'));
    if (!ch || start === null || stop === null || stop <= start) return;
    if (stop < this.from || start > this.to) return;
    const title = inner(block, 'title');
    if (!title) return;
    let desc = inner(block, 'desc');
    if (desc.length > MAX_DESC) desc = desc.slice(0, MAX_DESC - 1) + '…';
    (this.programs[ch] ??= []).push([start, stop, title, desc]);
    this.count++;
  }

  done(now = Date.now()): XmltvData {
    for (const k of Object.keys(this.programs)) this.programs[k].sort((a, b) => a[0] - b[0]);
    return { programs: this.programs, names: this.names, at: now };
  }
}

export function parseXmltv(text: string, from: number, to: number): XmltvData {
  const p = new XmltvParser(from, to);
  // Em bocados, como na TV (garante o mesmo caminho nos testes).
  for (let i = 0; i < text.length; i += 4096) p.push(text.slice(i, i + 4096));
  return p.done();
}

const toProgram = (r: XmltvRow): EpgProgram => ({ start: new Date(r[0]), end: new Date(r[1]), title: r[2], description: r[3] });

export interface ProgramHit {
  /** Id do canal no XMLTV. */
  xmltvId: string;
  program: EpgProgram;
}

/** Guia carregado, com procura por canal e por título. */
export class XmltvGuide {
  private readonly lower = new Map<string, string>();
  private titles: Map<string, string[]> | null = null;

  constructor(readonly data: XmltvData) {
    for (const id of Object.keys(data.programs)) this.lower.set(id.toLowerCase(), id);
  }

  get channels(): number {
    return Object.keys(this.data.programs).length;
  }

  /** Id do XMLTV que corresponde a um canal (tvg-id, depois nome). */
  idFor(ch: { epgId?: string; name: string }): string | null {
    const e = (ch.epgId ?? '').trim();
    if (e) {
      if (this.data.programs[e]) return e;
      const l = this.lower.get(e.toLowerCase());
      if (l) return l;
    }
    const byName = this.data.names[normalizeForSearch(ch.name)];
    return byName && this.data.programs[byName] ? byName : null;
  }

  programsFor(ch: { epgId?: string; name: string }): EpgProgram[] {
    const id = this.idFor(ch);
    return id ? this.data.programs[id].map(toProgram) : [];
  }

  /** Programas com estas palavras no título (agora ou a seguir primeiro). */
  search(query: string, now = Date.now(), limit = 80): ProgramHit[] {
    const q = normalizeForSearch(query);
    if (q.length < 2) return [];
    const words = q.split(' ');
    const hits: ProgramHit[] = [];
    // Títulos normalizados uma só vez (a 1.ª pesquisa paga, as outras são rápidas).
    if (!this.titles) {
      this.titles = new Map();
      for (const id of Object.keys(this.data.programs)) this.titles.set(id, this.data.programs[id].map((r) => normalizeForSearch(r[2])));
    }
    for (const id of Object.keys(this.data.programs)) {
      const titles = this.titles.get(id)!;
      const rows = this.data.programs[id];
      for (let i = 0; i < rows.length; i++) {
        const r = rows[i];
        if (r[1] < now) continue;
        const t = titles[i];
        if (words.every((w) => t.includes(w))) hits.push({ xmltvId: id, program: toProgram(r) });
      }
    }
    hits.sort((a, b) => a.program.start.getTime() - b.program.start.getTime());
    return hits.slice(0, limit);
  }
}
