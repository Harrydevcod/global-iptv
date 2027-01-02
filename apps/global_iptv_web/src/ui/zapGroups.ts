// Países e categorias para a lista por cima do vídeo (OK OK, seta esquerda),
// agrupados como no catálogo: um título por país e as categorias dele.
import { categoryCountry, cleanCategoryName, compareCountries, otherCountry, type CategoryCountry } from '../core/categories';
import type { Category } from '../core/xtream';
import { tr } from '../i18n';
import type { ZapGroup } from './ZapList';

export interface ZapGroups<T> {
  groups: ZapGroup[];
  lists: Map<string, T[]>;
}

/** [first] são grupos fixos no topo (lista atual, favoritos…); vazios ficam de fora. */
export function buildZapGroups<T extends { categoryId: string }>(
  items: T[],
  categories: Category[],
  first: { id: string; title: string; items: T[] }[],
): ZapGroups<T> {
  const lists = new Map<string, T[]>();
  const groups: ZapGroup[] = [];
  for (const f of first) {
    if (!f.items.length) continue;
    lists.set(f.id, f.items);
    groups.push({ id: f.id, title: f.title, count: f.items.length });
  }
  const byCat = new Map<string, T[]>();
  for (const it of items) {
    const l = byCat.get(it.categoryId);
    if (l) l.push(it);
    else byCat.set(it.categoryId, [it]);
  }
  const countries = new Map<string, { country: CategoryCountry; cats: Category[] }>();
  for (const c of categories) {
    if (!byCat.get(c.id)?.length) continue;
    const country = categoryCountry(c.name);
    const e = countries.get(country.name);
    if (e) e.cats.push(c);
    else countries.set(country.name, { country, cats: [c] });
  }
  for (const { country, cats } of [...countries.values()].sort((a, b) => compareCountries(a.country, b.country))) {
    const cn = country.name === otherCountry.name ? tr('Outros') : country.name;
    groups.push({ id: 'h:' + country.name, title: cn, header: true });
    for (const c of cats) {
      const l = byCat.get(c.id)!;
      lists.set('c:' + c.id, l);
      const name = cleanCategoryName(c.name);
      groups.push({ id: 'c:' + c.id, title: name, count: l.length, full: `${cn} – ${name}` });
    }
  }
  return { groups, lists };
}
