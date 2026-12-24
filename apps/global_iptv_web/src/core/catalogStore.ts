// Cópia dos catálogos na própria TV (IndexedDB), para a app abrir já com a
// lista da última vez e atualizar em segundo plano. A chave é servidor +
// utilizador (nunca a palavra-passe).

const DB = 'giptv-catalog';
const STORE = 'lists';

function open(): Promise<IDBDatabase | null> {
  return new Promise((resolve) => {
    try {
      if (typeof indexedDB === 'undefined') return resolve(null);
      const req = indexedDB.open(DB, 1);
      req.onupgradeneeded = () => req.result.createObjectStore(STORE);
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => resolve(null);
      req.onblocked = () => resolve(null);
    } catch {
      resolve(null);
    }
  });
}

let db: Promise<IDBDatabase | null> | null = null;
const conn = () => (db ??= open());

export async function readList<T>(key: string): Promise<T | null> {
  const d = await conn();
  if (!d) return null;
  return new Promise((resolve) => {
    try {
      const req = d.transaction(STORE, 'readonly').objectStore(STORE).get(key);
      req.onsuccess = () => resolve((req.result as T | undefined) ?? null);
      req.onerror = () => resolve(null);
    } catch {
      resolve(null);
    }
  });
}

export async function writeList(key: string, value: unknown): Promise<void> {
  const d = await conn();
  if (!d) return;
  await new Promise<void>((resolve) => {
    try {
      const tx = d.transaction(STORE, 'readwrite');
      tx.objectStore(STORE).put(value, key);
      tx.oncomplete = () => resolve();
      tx.onerror = () => resolve();
      tx.onabort = () => resolve();
    } catch {
      resolve();
    }
  });
}

export async function deleteList(key: string): Promise<void> {
  const d = await conn();
  if (!d) return;
  await new Promise<void>((resolve) => {
    try {
      const tx = d.transaction(STORE, 'readwrite');
      tx.objectStore(STORE).delete(key);
      tx.oncomplete = () => resolve();
      tx.onerror = () => resolve();
      tx.onabort = () => resolve();
    } catch {
      resolve();
    }
  });
}

/**
 * Lê a cópia com o nome novo (opaco); se só existir com o nome antigo (servidor
 * e utilizador à vista), passa-a para o novo e apaga a antiga.
 */
export async function readMigrating<T>(key: string, oldKey: string, fix?: (v: T) => T): Promise<T | null> {
  const v = await readList<T>(key);
  if (v) return v;
  const old = await readList<T>(oldKey);
  if (!old) return null;
  const moved = fix ? fix(old) : old;
  await writeList(key, moved);
  await deleteList(oldKey);
  return moved;
}

/** Apaga as cópias (ex.: terminar sessão). */
export async function clearLists(): Promise<void> {
  const d = await conn();
  if (!d) return;
  await new Promise<void>((resolve) => {
    try {
      const tx = d.transaction(STORE, 'readwrite');
      tx.objectStore(STORE).clear();
      tx.oncomplete = () => resolve();
      tx.onerror = () => resolve();
    } catch {
      resolve();
    }
  });
}

/** Cópias com menos disto não se voltam a pedir ao abrir. */
export const FRESH_MS = 30 * 60000;
