// Onde vem o guia XMLTV de cada conta, e o carregamento com cópia no aparelho.
import { Gunzip } from 'fflate';
import { readList, writeList } from './catalogStore';
import { clearEpgCache } from './epg';
import { XmltvGuide, XmltvParser, type XmltvData } from './xmltv';
import type { XtreamClient } from './xtream';

const REFRESH_MS = 12 * 3600 * 1000;
const urlKey = (account: string) => 'giptv.xmltv.' + account;
const storeKey = (account: string) => account + '|xmltv';

/** Endereço escolhido em Definições ('' = nenhum). */
export function savedXmltvUrl(accountKey: string): string {
  try {
    return localStorage.getItem(urlKey(accountKey)) ?? '';
  } catch {
    return '';
  }
}

export function setXmltvUrl(accountKey: string, url: string): void {
  try {
    if (url.trim()) localStorage.setItem(urlKey(accountKey), url.trim());
    else localStorage.removeItem(urlKey(accountKey));
  } catch {
    // segue
  }
}

/** Guia a usar: o de Definições, senão o que a lista M3U indica. */
/** Valor guardado que quer dizer "o xmltv.php do próprio servidor" (sem mostrar a palavra-passe). */
export const SERVER_GUIDE = 'server';

export async function xmltvUrlFor(client: XtreamClient): Promise<string> {
  const saved = savedXmltvUrl(client.accountKey);
  if (saved === SERVER_GUIDE) return client.serverXmltvUrl() ?? '';
  return saved || (await client.playlistGuideUrl()) || '';
}

interface Stored extends XmltvData {
  url: string;
}

/** Descarrega e lê o XMLTV aos bocados (também .gz). */
export async function downloadXmltv(client: XtreamClient, url: string, now = Date.now()): Promise<XmltvData> {
  const parser = new XmltvParser(now - 24 * 3600000, now + 36 * 3600000);
  const dec = new TextDecoder('utf-8');
  let gz: Gunzip | null = null;
  let first = true;
  const text = (bytes: Uint8Array) => parser.push(dec.decode(bytes, { stream: true }));
  await client.fetchChunks(url, (bytes) => {
    if (first) {
      first = false;
      // Ficheiro comprimido (1f 8b), mesmo sem .gz no nome.
      if (bytes[0] === 0x1f && bytes[1] === 0x8b) gz = new Gunzip((chunk) => text(chunk));
    }
    if (gz) gz.push(bytes);
    else text(bytes);
  });
  if (gz) (gz as Gunzip).push(new Uint8Array(0), true);
  parser.push(dec.decode());
  return parser.done(now);
}

let current: { key: string; url: string; guide: XmltvGuide } | null = null;
const listeners = new Set<() => void>();
export function onGuideChange(fn: () => void): () => void {
  listeners.add(fn);
  return () => listeners.delete(fn);
}

function use(client: XtreamClient, url: string, data: XmltvData): XmltvGuide {
  const guide = new XmltvGuide(data);
  client.guide = guide;
  current = { key: client.accountKey, url, guide };
  clearEpgCache();
  listeners.forEach((f) => f());
  return guide;
}

export function currentGuide(client: XtreamClient | null): XmltvGuide | null {
  return client && current?.key === client.accountKey ? current.guide : null;
}

/** Guia da conta: cópia guardada (até 12 h), senão descarrega. null = sem guia externo. */
export async function loadGuide(client: XtreamClient, force = false): Promise<XmltvGuide | null> {
  const url = await xmltvUrlFor(client);
  if (!url) {
    if (client.guide) {
      client.guide = null;
      current = null;
      clearEpgCache();
      listeners.forEach((f) => f());
    }
    return null;
  }
  if (!force && current?.key === client.accountKey && current.url === url && Date.now() - current.guide.data.at < REFRESH_MS) {
    client.guide = current.guide;
    return current.guide;
  }
  if (!force) {
    const saved = await readList<Stored>(storeKey(client.accountKey)).catch(() => null);
    if (saved && saved.url === url && Date.now() - saved.at < REFRESH_MS) return use(client, url, saved);
  }
  const data = await downloadXmltv(client, url);
  void writeList(storeKey(client.accountKey), { ...data, url }).catch(() => undefined);
  return use(client, url, data);
}
