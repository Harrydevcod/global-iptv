// Pen / disco USB na Samsung (Tizen Filesystem API, a "antiga", que existe do 2.3 ao 9).
// https://developer.samsung.com/smarttv/develop/guides/data-handling/handling-usb-storages.html
// Precisa das permissões filesystem.read/write no config.xml (pacote 0.4.0 ou mais novo).
import { subtitleExt } from '../subtitles/parse';

interface TFile {
  name: string;
  fullPath: string;
  isDirectory: boolean;
  fileSize?: number;
  listFiles(ok: (files: TFile[]) => void, fail?: (e: unknown) => void): void;
  openStream(mode: 'r', ok: (s: TStream) => void, fail?: (e: unknown) => void, encoding?: string): void;
}
interface TStream {
  bytesAvailable: number;
  readBytes(n: number): number[];
  close(): void;
}
interface TFilesystem {
  listStorages(ok: (s: { label: string; type: string; state: string }[]) => void, fail?: (e: unknown) => void): void;
  resolve(location: string, ok: (f: TFile) => void, fail?: (e: unknown) => void, mode?: string): void;
}

function fs(): TFilesystem | null {
  return ((window as unknown as { tizen?: { filesystem?: TFilesystem } }).tizen?.filesystem) ?? null;
}

export type UsbProblem = 'no-api' | 'no-permission' | 'no-usb';

export class UsbError extends Error {
  constructor(readonly problem: UsbProblem) {
    super(problem);
  }
}

function asUsbError(e: unknown): UsbError {
  const name = String((e as { name?: string })?.name ?? e);
  return new UsbError(/security|permission/i.test(name) ? 'no-permission' : 'no-usb');
}

export interface UsbFile {
  name: string;
  /** Caminho mostrado (sem o nome interno do dispositivo). */
  path: string;
  file: TFile;
}

export const usbAvailable = (): boolean => fs() !== null;

function listStorages(): Promise<string[]> {
  const f = fs();
  if (!f) return Promise.reject(new UsbError('no-api'));
  return new Promise((ok, fail) => {
    try {
      f.listStorages(
        (s) => ok(s.filter((x) => x.label.startsWith('removable') && x.state === 'MOUNTED').map((x) => x.label)),
        (e) => fail(asUsbError(e)),
      );
    } catch (e) {
      fail(asUsbError(e));
    }
  });
}

function resolve(label: string): Promise<TFile> {
  return new Promise((ok, fail) => {
    try {
      fs()!.resolve(label, ok, (e) => fail(asUsbError(e)), 'r');
    } catch (e) {
      fail(asUsbError(e));
    }
  });
}

function list(dir: TFile): Promise<TFile[]> {
  return new Promise((ok) => {
    try {
      dir.listFiles(ok, () => ok([]));
    } catch {
      ok([]);
    }
  });
}

const skip = /^(\.|\$RECYCLE|System Volume Information|LOST\.DIR|Android)/i;

/** Procura legendas (.srt/.vtt) em todas as pens/discos ligados, até 4 pastas de fundo. */
export async function findSubtitleFiles(limit = 3000): Promise<UsbFile[]> {
  const storages = await listStorages();
  if (!storages.length) throw new UsbError('no-usb');
  const out: UsbFile[] = [];
  let seen = 0;
  for (const label of storages) {
    const root = await resolve(label);
    const walk = async (dir: TFile, path: string, depth: number): Promise<void> => {
      for (const f of await list(dir)) {
        if (++seen > limit) return;
        if (skip.test(f.name)) continue;
        const p = path ? `${path}/${f.name}` : f.name;
        if (f.isDirectory) {
          if (depth < 4) await walk(f, p, depth + 1);
        } else if (subtitleExt.test(f.name)) out.push({ name: f.name, path: p, file: f });
      }
    };
    await walk(root, storages.length > 1 ? label.replace('removable_', '') : '', 0);
  }
  return out;
}

/** Lê o ficheiro inteiro (as legendas têm poucas centenas de KB). */
export function readUsbFile(f: UsbFile, max = 2_000_000): Promise<Uint8Array> {
  return new Promise((ok, fail) => {
    try {
      f.file.openStream(
        'r',
        (s) => {
          try {
            const n = Math.min(s.bytesAvailable, max);
            const bytes = Uint8Array.from(s.readBytes(n));
            s.close();
            ok(bytes);
          } catch (e) {
            fail(asUsbError(e));
          }
        },
        (e) => fail(asUsbError(e)),
      );
    } catch (e) {
      fail(asUsbError(e));
    }
  });
}
