import type { ReactNode } from 'react';
import {
  categoryCountry,
  categoryGenre,
  cleanCategoryName,
  compareCountries,
  genreLabels,
  genreOrder,
  type CategoryCountry,
  type CategoryGenre,
} from '../core/categories';
import type { Category } from '../core/xtream';
import { Segmented } from './Button';
import { useTv } from './focus';
import { Icon } from './Icon';
import type { IconName } from './icons';
import { TextField } from './TextField';
import { tr } from '../i18n';

// Barra lateral do catálogo (xtream_screen.dart): pesquisa, atalhos e
// categorias agrupadas por país ou por tipo.

export function SideNavItem({ icon, label, selected, onPress, focusKey }: { icon: IconName; label: string; selected: boolean; onPress(): void; focusKey?: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div
      ref={ref}
      onClick={onPress}
      className="relative flex items-center h-11 rounded-xl pl-4 pr-3 my-[2px]"
      style={{ background: focused ? 'var(--c-surface-focus)' : selected ? 'var(--c-primary-20)' : 'transparent', boxShadow: focused ? '0 0 0 3px var(--c-white)' : undefined }}
    >
      <Icon name={icon} size={22} style={{ color: selected ? 'var(--c-accent)' : 'var(--c-muted)' }} />
      <span className={`ml-3 text-[15px] ellipsis ${selected ? 'font-bold text-white' : 'text-[var(--c-ink)]'}`}>{label}</span>
    </div>
  );
}

export interface Group {
  id: string;
  label: string;
  code?: string;
  icon?: IconName;
  items: { cat: Category; label: string; count: number }[];
}

export type GroupMode = 'countries' | 'genres';

/** Agrupa as categorias com conteúdo por país ou por tipo. */
export function buildGroups(categories: Category[], counts: Map<string, number>, mode: GroupMode): Group[] {
  const cats = categories.filter((c) => counts.get(c.id));
  if (mode === 'countries') {
    const by = new Map<string, { country: CategoryCountry; items: Group['items'] }>();
    for (const cat of cats) {
      const country = categoryCountry(cat.name);
      const id = country.code || 'other';
      if (!by.has(id)) by.set(id, { country, items: [] });
      by.get(id)!.items.push({ cat, label: cleanCategoryName(cat.name), count: counts.get(cat.id) ?? 0 });
    }
    return Array.from(by.entries())
      .sort((a, b) => compareCountries(a[1].country, b[1].country))
      .map(([id, v]) => ({ id: 'c' + id, label: tr(v.country.name), code: v.country.code || undefined, icon: 'public' as IconName, items: v.items }));
  }
  const by = new Map<CategoryGenre, Group['items']>();
  for (const cat of cats) {
    const g = categoryGenre(cat.name);
    if (!by.has(g)) by.set(g, []);
    by.get(g)!.push({ cat, label: cat.name, count: counts.get(cat.id) ?? 0 });
  }
  return genreOrder.filter((g) => by.has(g)).map((g) => ({ id: 'g' + g, label: tr(genreLabels[g]), icon: 'category' as IconName, items: by.get(g)! }));
}

export function countBy<T extends { categoryId: string }>(list: T[]): Map<string, number> {
  const m = new Map<string, number>();
  for (const c of list) m.set(c.categoryId, (m.get(c.categoryId) ?? 0) + 1);
  return m;
}

function GroupHeader({ g, open, onToggle }: { g: Group; open: boolean; onToggle(): void }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey: `grp-${g.id}`, onEnterPress: onToggle });
  return (
    <div ref={ref} onClick={onToggle} className="flex items-center h-12 rounded-xl px-2" style={{ background: focused ? 'var(--c-surface-focus)' : 'transparent', boxShadow: focused ? '0 0 0 3px var(--c-white)' : undefined }}>
      {g.code ? (
        <span className="flex-none w-[38px] h-6 flex items-center justify-center rounded-md text-[12px] font-extrabold" style={{ border: '1px solid var(--c-white-25)', background: 'var(--c-white-06)' }}>
          {g.code}
        </span>
      ) : (
        <Icon name={g.icon ?? 'public'} size={24} className="flex-none" style={{ color: 'var(--c-ink)' }} />
      )}
      <span className="ml-4 flex-1 text-[15px] font-medium ellipsis">
        {g.label} ({g.items.length})
      </span>
      <Icon name={open ? 'expand_less' : 'expand_more'} size={22} />
    </div>
  );
}

function CategoryItem({ label, count, selected, onPress }: { label: string; count: number; selected: boolean; onPress(): void }) {
  const { ref, focused } = useTv<HTMLDivElement>({ onEnterPress: onPress });
  return (
    <div
      ref={ref}
      onClick={onPress}
      className={`relative flex items-center rounded-xl pl-[58px] pr-3 ${focused ? 'min-h-[40px] py-[7px]' : 'h-10'}`}
      style={{ background: focused ? 'var(--c-surface-focus)' : selected ? 'var(--c-primary-20)' : 'transparent', boxShadow: focused ? '0 0 0 3px var(--c-white)' : undefined }}
    >
      {selected && <div className="absolute left-[44px] top-[10px] w-1 h-5 rounded-sm bg-accent" />}
      <span className={`flex-1 min-w-0 text-[14px] ${focused ? 'line-clamp-2 leading-[18px] break-words' : 'ellipsis'} ${selected ? 'font-bold text-white' : 'text-[var(--c-ink)]'}`}>{label}</span>
      <span className="ml-2 flex-none text-[13px] text-muted">{count}</span>
    </div>
  );
}

export function CategorySidebar({
  searchLabel,
  query,
  onQuery,
  shortcuts,
  groups,
  mode,
  onMode,
  open,
  onOpen,
  selected,
  onSelect,
}: {
  searchLabel: string;
  query: string;
  onQuery(v: string): void;
  shortcuts: ReactNode;
  groups: Group[];
  mode: GroupMode;
  onMode(m: GroupMode): void;
  open: string[];
  onOpen(ids: string[]): void;
  /** Categoria escolhida (id) ou null. */
  selected: string | null;
  onSelect(categoryId: string): void;
}) {
  return (
    <div className="w-[280px] flex-none flex flex-col min-h-0">
      <TextField dense icon="search" label={searchLabel} value={query} onChange={onQuery} />
      <div className="mt-3">{shortcuts}</div>
      <div className="my-3 h-px bg-line" />
      <Segmented<GroupMode>
        value={mode}
        onChange={onMode}
        options={[
          { value: 'countries', label: tr('Países'), icon: 'public' },
          { value: 'genres', label: tr('Tipos'), icon: 'category' },
        ]}
      />
      <div className="mt-3 -ml-1 pl-1 pr-1 flex-1 min-h-0 overflow-y-auto">
        {groups.map((g) => {
          const isOpen = open.includes(g.id);
          return (
            <div key={g.id}>
              <GroupHeader g={g} open={isOpen} onToggle={() => onOpen(isOpen ? open.filter((x) => x !== g.id) : [...open, g.id])} />
              {isOpen && g.items.map((it) => <CategoryItem key={it.cat.id} label={it.label} count={it.count} selected={selected === it.cat.id} onPress={() => onSelect(it.cat.id)} />)}
            </div>
          );
        })}
      </div>
    </div>
  );
}
