// Países preferidos em Filmes e Séries, por perfil (lib/core/featured_prefs.dart).
// Vazio = todo o catálogo. limit=true vale para tudo (categorias, filas e
// destaques); false = só para os destaques.
import { categoryCountry } from './categories';
import type { Category } from './xtream';

const KEY = 'giptv.vodCountries';

export interface VodCountries {
  codes: string[];
  limit: boolean;
}

/** Países que se podem escolher (os mais comuns nas listas IPTV). */
export const VOD_COUNTRY_CHOICES = ['CV', 'PT', 'BR', 'AO', 'MZ', 'US', 'GB', 'FR', 'ES', 'IT', 'DE', 'NL', 'TR', 'IN'];

const keyFor = (profileId: string) => `${KEY}#${profileId}`;

export function loadVodCountries(profileId: string): VodCountries {
  try {
    const v = JSON.parse(localStorage.getItem(keyFor(profileId)) ?? '{}') as Partial<VodCountries>;
    return { codes: Array.isArray(v.codes) ? v.codes.filter((c) => typeof c === 'string') : [], limit: v.limit !== false };
  } catch {
    return { codes: [], limit: true };
  }
}

export function saveVodCountries(profileId: string, v: VodCountries): void {
  localStorage.setItem(keyFor(profileId), JSON.stringify(v));
}

/**
 * Aplica os países: devolve o que se mostra e o "monte" dos destaques.
 * Se nenhum país escolhido existir neste catálogo, não esconde nada.
 */
export function applyVodCountries<T extends { categoryId: string }>(
  items: T[],
  categories: Category[],
  prefs: VodCountries,
): { items: T[]; categories: Category[]; featuredPool: T[] } {
  if (!prefs.codes.length) return { items, categories, featuredPool: items };
  const cats = categories.filter((c) => prefs.codes.includes(categoryCountry(c.name).code));
  if (!cats.length) return { items, categories, featuredPool: items };
  const ids = new Set(cats.map((c) => c.id));
  const mine = items.filter((i) => ids.has(i.categoryId));
  if (prefs.limit) return { items: mine, categories: cats, featuredPool: mine };
  return { items, categories, featuredPool: mine.length ? mine : items };
}
