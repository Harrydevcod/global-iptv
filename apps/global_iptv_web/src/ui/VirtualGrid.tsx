import { useEffect, useRef, useState, type ReactNode } from 'react';
import { useTv } from './focus';

/**
 * Grelha (ou lista, com 1 coluna) com milhares de itens: um só elemento
 * focável que move o cursor com as setas e só desenha as linhas à vista.
 */
export function VirtualGrid<T>({
  items,
  cols,
  rowHeight,
  cursor,
  setCursor,
  onOpen,
  render,
  focusKey,
}: {
  items: T[];
  cols: number;
  rowHeight: number;
  cursor: number;
  setCursor(i: number): void;
  onOpen(i: number): void;
  render(item: T, index: number, active: boolean): ReactNode;
  focusKey: string;
}) {
  const [height, setHeight] = useState(500);
  const [top, setTop] = useState(0);
  const st = useRef({ cursor, n: items.length, cols });
  st.current = { cursor, n: items.length, cols };
  const { ref, focused } = useTv<HTMLDivElement>({
    focusKey,
    scroll: false,
    onEnterPress: () => st.current.n && onOpen(st.current.cursor),
    onArrowPress: (dir) => {
      const { cursor: c, n, cols: k } = st.current;
      if (dir === 'left' && c % k > 0) return setCursor(c - 1), false;
      if (dir === 'right' && c % k < k - 1 && c < n - 1) return setCursor(c + 1), false;
      if (dir === 'up' && c >= k) return setCursor(c - k), false;
      if (dir === 'down' && Math.floor(c / k) < Math.floor((n - 1) / k)) return setCursor(Math.min(n - 1, c + k)), false;
      return dir !== 'down' && dir !== 'right';
    },
  });

  useEffect(() => {
    if (ref.current) setHeight(ref.current.clientHeight);
  }, []);

  const rows = Math.ceil(items.length / cols);
  const visibleRows = Math.max(1, Math.floor(height / rowHeight));
  useEffect(() => {
    const r = Math.floor(cursor / cols);
    setTop((t) => (r < t ? r : r >= t + visibleRows ? r - visibleRows + 1 : Math.min(t, Math.max(0, rows - visibleRows))));
  }, [cursor, cols, visibleRows, rows]);

  const first = top * cols;
  const slice = items.slice(first, first + (visibleRows + 1) * cols);
  return (
    <div ref={ref} className="relative h-full overflow-hidden">
      {slice.map((it, k) => {
        const i = first + k;
        const r = Math.floor(i / cols) - top;
        const c = i % cols;
        return (
          <div
            key={i}
            onClick={() => {
              setCursor(i);
              onOpen(i);
            }}
            className="absolute"
            style={{ top: r * rowHeight, left: `${(c / cols) * 100}%`, width: `${100 / cols}%`, height: rowHeight }}
          >
            {render(it, i, focused && i === cursor)}
          </div>
        );
      })}
      {rows > visibleRows && (
        <div className="absolute right-0 w-[3px] rounded-sm bg-[rgba(255,255,255,0.25)]" style={{ top: (top / rows) * height, height: Math.max(24, (visibleRows / rows) * height) }} />
      )}
    </div>
  );
}
