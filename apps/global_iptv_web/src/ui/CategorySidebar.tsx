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
      style={{ background: focused ? '#222b45' : selected ? 'rgba(255,152,0,0.16)' : 'transparent', boxShadow: focused ? '0 0 0 3px #fff' : undefined }}
    >
      {selected && <div className="absolute left-[2px] top-[10px] w-1 h-6 rounded-sm bg-accent" />}
      <Icon name={icon} size={22} style={{ color: selected ? '#ff9800' : '#b6bfd3' }} />
      <span className={`ml-3 text-[15px] ellipsis ${selected ? 'font-bold text-white' : 'text-[#dfe4ee]'}`}>{label}</span>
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
    <div ref={ref} onClick={onToggle} className="flex items-center h-12 rounded-xl px-2" style={{ background: focused ? '#222b45' : 'transparent', boxShadow: focused ? '0 0 0 3px #fff' : undefined }}>
      {g.code ? (
        <span className="flex-none w-[38px] h-6 flex items-center justify-center rounded-md text-[12px] font-extrabold" style={{ border: '1px solid rgba(255,255,255,0.25)', background: 'rgba(255,255,255,0.06)' }}>
          {g.code}
        </span>
      ) : (
        <Icon name={g.icon ?? 'public'} size={24} className="flex-none" style={{ color: '#dfe4ee' }} />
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
      className="relative flex items-center h-10 rounded-xl pl-[58px] pr-3"
      style={{ background: focused ? '#222b45' : selected ? 'rgba(255,152,0,0.16)' : 'transparent', boxShadow: focused ? '0 0 0 3px #fff' : undefined }}
    >
      {selected && <div className="absolute left-[44px] top-[10px] w-1 h-5 rounded-sm bg-accent" />}
      <span className={`flex-1 text-[14px] ellipsis ${selected ? 'font-bold text-white' : 'text-[#dfe4ee]'}`}>{label}</span>
      <span className="ml-2 text-[13px] text-muted">{count}</span>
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
      <div className="mt-3 flex-1 min-h-0 overflow-y-auto pr-1">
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
