import { useEffect, useRef, useState, type ReactNode } from 'react';

// Filas de capas montadas só perto do ecrã. Em Filmes e Séries havia até 24
// filas x 20 capas (480 cartões focáveis) montadas ao mesmo tempo; na TV de
// 2020 isso pesava na memória e no comando. Longe do ecrã fica só um espaço
// com a altura da fila, para a página não saltar.
const watchers = new Map<Element, (near: boolean) => void>();
let io: IntersectionObserver | null = null;

function observer(): IntersectionObserver | null {
  if (io || typeof IntersectionObserver === 'undefined') return io;
  // ~3 filas acima e abaixo: a seta para baixo encontra sempre a fila seguinte montada.
  io = new IntersectionObserver((entries) => {
    for (const e of entries) watchers.get(e.target)?.(e.isIntersecting);
  }, { rootMargin: '1100px 0px' });
  return io;
}

export function LazyRow({ children, eager, estimate = 300 }: { children: ReactNode; eager?: boolean; estimate?: number }) {
  const box = useRef<HTMLDivElement>(null);
  const [near, setNear] = useState(() => !!eager || observer() === null);
  const height = useRef(estimate);
  useEffect(() => {
    const el = box.current;
    const o = observer();
    if (!el || !o) return;
    watchers.set(el, (n) => {
      if (!n && el.firstElementChild) height.current = (el.firstElementChild as HTMLElement).offsetHeight || height.current;
      setNear(n);
    });
    o.observe(el);
    return () => {
      o.unobserve(el);
      watchers.delete(el);
    };
  }, []);
  return (
    <div ref={box} style={near ? undefined : { height: height.current }}>
      {near ? children : null}
    </div>
  );
}
