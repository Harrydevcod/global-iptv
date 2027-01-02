// "Ver de novo" (catch-up / timeshift do Xtream), porte de lib/core/catchup.dart.
// O servidor só guarda o arquivo dos canais com tv_archive = 1, durante
// tv_archive_duration dias. O endereço pede a hora de início na hora do
// próprio servidor, no formato AAAA-MM-DD:HH-MM.
import type { EpgProgram } from './epg';

/** Dias de arquivo a partir de uma linha de get_live_streams. */
export function archiveDaysOf(row: Record<string, unknown>): number {
  if (String(row.tv_archive ?? '').trim() !== '1') return 0;
  const d = parseInt(String(row.tv_archive_duration ?? ''), 10) || 0;
  return Math.max(0, Math.min(30, d));
}

/** Pode-se ver de novo? Já terminou e começou dentro do arquivo. */
export function canCatchUp(p: EpgProgram, now: Date, archiveDays: number): boolean {
  if (archiveDays <= 0) return false;
  const oldest = now.getTime() - archiveDays * 86400000;
  return p.end.getTime() <= now.getTime() && p.start.getTime() > oldest;
}

/**
 * Diferença (minutos) entre a hora do servidor e UTC, de server_info:
 * time_now (hora local do servidor) e timestamp_now (epoch). Arredonda ao
 * quarto de hora; sem dados, 0.
 */
export function serverOffsetFrom(info: Record<string, unknown> | null | undefined): number {
  const m = /^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})(?::(\d{2}))?/.exec(String(info?.time_now ?? '').trim());
  const epoch = parseInt(String(info?.timestamp_now ?? ''), 10);
  if (!m || !epoch) return 0;
  const asUtc = Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +(m[6] ?? 0));
  const minutes = Math.round((asUtc - epoch * 1000) / 60000);
  const rounded = Math.round(minutes / 15) * 15;
  return Math.max(-14 * 60, Math.min(14 * 60, rounded));
}

const two = (n: number) => String(n).padStart(2, '0');

/** Hora de início no formato do timeshift (2026-12-17:20-30). */
export function timeshiftStart(start: Date, offsetMin: number): string {
  const t = new Date(start.getTime() + offsetMin * 60000);
  return `${t.getUTCFullYear()}-${two(t.getUTCMonth() + 1)}-${two(t.getUTCDate())}:${two(t.getUTCHours())}-${two(t.getUTCMinutes())}`;
}

/** Minutos a pedir: a duração do programa, arredondada para cima. */
export function timeshiftMinutes(p: EpgProgram): number {
  const s = Math.round((p.end.getTime() - p.start.getTime()) / 1000);
  return Math.max(1, Math.min(24 * 60, Math.ceil(s / 60)));
}
