// Diagnóstico para o suporte: um texto curto que cabe num código QR. O cliente
// aponta o telemóvel, copia o texto e envia por WhatsApp/e-mail. Não leva
// servidor, utilizador nem palavra-passe (o registo de erros já os apaga).
import type { ErrorEntry } from './errorLog';

export interface DiagnosticInfo {
  version: string;
  commit: string;
  device: string;
  engine: string;
  format: string;
  quality: string;
  latency: string;
  lang: string;
  errors: readonly ErrorEntry[];
  now?: number;
}

/** Limite para o QR ser lido sem esforço pela câmara de um telemóvel. */
export const DIAG_MAX = 1200;

const two = (n: number) => String(n).padStart(2, '0');
const when = (t: number) => {
  const d = new Date(t);
  return `${two(d.getDate())}/${two(d.getMonth() + 1)} ${two(d.getHours())}:${two(d.getMinutes())}`;
};

export function buildDiagnostic(i: DiagnosticInfo): string {
  const head = [
    `Global IPTV ${i.version} (${i.commit})`,
    `TV: ${i.device}`,
    `Leitor: ${i.engine} · ${i.format} · qualidade ${i.quality} · atraso ${i.latency} · ${i.lang}`,
    `Hora: ${when(i.now ?? Date.now())}`,
    i.errors.length ? `Erros (${i.errors.length}, mais recentes primeiro):` : 'Sem erros registados.',
  ].join('\n');
  let out = head;
  for (const e of i.errors) {
    const line = `\n${when(e.t)} ${e.where}: ${e.msg}`.slice(0, 160);
    if (out.length + line.length > DIAG_MAX) {
      out += '\n…';
      break;
    }
    out += line;
  }
  return out;
}
