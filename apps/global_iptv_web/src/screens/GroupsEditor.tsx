import { useEffect, useMemo, useRef, useState } from 'react';
import { useAllowed, useApp, useLibraryVersion } from '../app/state';
import { cleanCategoryName } from '../core/categories';
import { loadLive, peekLive, type LiveData } from '../core/liveCache';
import { searchByName } from '../core/search';
import { AppBar } from '../ui/AppBar';
import { Button } from '../ui/Button';
import { countBy } from '../ui/CategorySidebar';
import { FocusContext, setFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import { KeyHints } from '../ui/KeyHints';
import { TextField } from '../ui/TextField';
import { tr } from '../i18n';

// "Organizar grupos" (como a Smarters): esconder grupos de canais que não
// interessam e fixar os preferidos no topo da barra lateral. Lista virtual com
// um só elemento focável, porque há fornecedores com mais de mil grupos.

const ROW = 60;

interface Row {
  id: string;
  name: string;
  count: number;
}

export function GroupsEditor() {
  const app = useApp();
  const client = app.client!;
  const lib = app.library!;
  useLibraryVersion();
  const [data, setData] = useState<LiveData | null>(peekLive(client) ?? null);
  const [query, setQuery] = useState('');
  const [cursor, setCursor] = useState(0);

  useEffect(() => {
    if (!data) void loadLive(client).then(setData).catch(() => undefined);
  }, []);

  const allowed = useAllowed(data?.channels ?? [], data?.categories);
  const rows = useMemo<Row[]>(() => {
    const counts = countBy(allowed.items);
    const all = allowed.categories.filter((c) => counts.get(c.id)).map((c) => ({ id: c.id, name: cleanCategoryName(c.name), count: counts.get(c.id) ?? 0 }));
    // Fixados primeiro, pela ordem escolhida; depois os outros como vêm do fornecedor.
    const pinned = lib.pinnedGroups.map((id) => all.find((r) => r.id === id)).filter((r): r is Row => !!r);
    const rest = all.filter((r) => !lib.pinnedGroups.includes(r.id));
    const list = [...pinned, ...rest];
    return query.trim() ? searchByName(list, query, 300) : list;
  }, [data, query, lib.pinnedGroups, allowed.hidden]);

  const hiddenCount = lib.hiddenGroups.length;
  const safe = Math.min(cursor, Math.max(0, rows.length - 1));

  const { ref: screenRef, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true, scroll: false });

  useEffect(() => {
    const t = setTimeout(() => setFocus(rows.length ? 'groups-list' : 'groups-search'), 0);
    return () => clearTimeout(t);
  }, [!!data]);

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={screenRef} className="w-full h-full flex flex-col">
        <AppBar title={tr('Organizar grupos')} onBack={app.back} />
        <div className="flex-1 min-h-0 flex" style={{ padding: '16px 48px 24px' }}>
          <div className="w-[300px] flex-none">
            <TextField focusKey="groups-search" dense icon="search" label={tr('Pesquisar grupos')} value={query} onChange={(v) => (setQuery(v), setCursor(0))} />
            <div className="mt-5 text-[15px] leading-[1.45] text-[var(--c-ink-2)]">
              {tr('Esconda os grupos que não vê e fixe os preferidos no topo da lista de canais. Fica guardado para este perfil.')}
            </div>
            <div className="mt-4 text-[14px] text-muted">
              {tr('{0} fixados, {1} escondidos', lib.pinnedGroups.length, hiddenCount)}
            </div>
            {hiddenCount > 0 && (
              <Button className="mt-4" variant="outlined" icon="visibility" label={tr('Mostrar todos')} onPress={() => lib.showAllGroups()} />
            )}
            <KeyHints
              className="mt-6"
              items={[
                [[{ text: 'OK' }], tr('esconder ou mostrar')],
                [['chevron_right'], tr('fixar no topo')],
                [[{ text: '1' }, { text: '2' }], tr('mudar a ordem dos fixados')],
              ]}
            />
          </div>
          <div className="ml-8 flex-1 min-w-0 flex flex-col">
            {!data ? (
              <div className="flex-1 flex items-center justify-center text-muted">{tr('A carregar canais…')}</div>
            ) : (
              <GroupList rows={rows} cursor={safe} setCursor={setCursor} />
            )}
          </div>
        </div>
      </div>
    </FocusContext.Provider>
  );
}

function GroupList({ rows, cursor, setCursor }: { rows: Row[]; cursor: number; setCursor(i: number): void }) {
  const app = useApp();
  const lib = app.library!;
  const [height, setHeight] = useState(520);
  const [top, setTop] = useState(0);
  const state = useRef({ cursor, rows });
  state.current = { cursor, rows };

  const pin = () => {
    const r = state.current.rows[state.current.cursor];
    if (!r) return;
    const on = lib.togglePinnedGroup(r.id);
    app.toast(on ? tr('{0} fixado no topo.', r.name) : tr('{0} deixou de estar fixado.', r.name));
  };
  const hide = () => {
    const r = state.current.rows[state.current.cursor];
    if (r) lib.toggleHiddenGroup(r.id);
  };
  const move = (by: -1 | 1) => {
    const { rows: list, cursor: c } = state.current;
    const r = list[c];
    if (!r || !lib.pinnedGroups.includes(r.id)) return;
    const j = c + by;
    if (j < 0 || j >= list.length || !lib.pinnedGroups.includes(list[j].id)) return;
    lib.movePinnedGroup(r.id, by);
    setCursor(j);
  };

  const { ref, focused } = useTv<HTMLDivElement>({
    focusKey: 'groups-list',
    scroll: false,
    onEnterPress: hide,
    onArrowPress: (dir) => {
      const { cursor: c, rows: list } = state.current;
      if (dir === 'up' && c > 0) return setCursor(c - 1), false;
      if (dir === 'down' && c < list.length - 1) return setCursor(c + 1), false;
      if (dir === 'right') return pin(), false;
      return true;
    },
  });

  // Teclas 1 e 2 do comando (e do teclado) sobem e descem um grupo fixado.
  useEffect(() => {
    if (!focused) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === '1' || e.keyCode === 49) move(-1);
      else if (e.key === '2' || e.keyCode === 50) move(1);
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [focused]);

  useEffect(() => {
    if (ref.current) setHeight(ref.current.clientHeight);
  }, []);

  useEffect(() => {
    const visible = Math.max(1, Math.floor(height / ROW));
    setTop((t) => {
      if (cursor < t) return cursor;
      if (cursor >= t + visible) return cursor - visible + 1;
      return Math.min(t, Math.max(0, rows.length - visible));
    });
  }, [cursor, height, rows.length]);

  const visible = Math.ceil(height / ROW) + 1;
  const slice = rows.slice(top, top + visible);

  if (!rows.length) return <div className="flex-1 flex items-center justify-center text-muted">{tr('Nenhum grupo encontrado.')}</div>;

  return (
    <div ref={ref} className="relative flex-1 min-h-0 overflow-hidden rounded-[14px]" style={{ border: '1px solid var(--c-white-13)' }}>
      {slice.map((r, k) => {
        const i = top + k;
        const hidden = lib.hiddenGroups.includes(r.id);
        const pinned = lib.pinnedGroups.includes(r.id);
        const active = i === cursor && focused;
        return (
          <div
            key={r.id}
            onClick={() => (setCursor(i), hide())}
            className="absolute left-0 w-full flex items-center px-5"
            style={{
              top: k * ROW,
              height: ROW,
              background: active ? 'var(--c-primary-32)' : i === cursor ? 'var(--c-white-05)' : 'transparent',
              opacity: hidden ? 0.5 : 1,
            }}
          >
            <Icon name={hidden ? 'visibility_off' : 'visibility'} size={22} className="flex-none" style={{ color: hidden ? 'var(--c-dim)' : 'var(--c-ink)' }} />
            <span className="ml-4 flex-1 text-[16px] ellipsis" style={{ textDecoration: hidden ? 'line-through' : undefined }}>
              {r.name}
            </span>
            <span className="ml-3 text-[13px] text-muted tabular">{tr('{0} canais', r.count)}</span>
            <Icon
              name={pinned ? 'star' : 'star_border'}
              size={22}
              className="ml-4 flex-none"
              style={{ color: pinned ? 'var(--c-accent-soft)' : 'var(--c-ink)' }}
            />
          </div>
        );
      })}
    </div>
  );
}
