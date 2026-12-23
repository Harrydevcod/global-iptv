import { useEffect, useRef, useState, type CSSProperties, type RefObject } from 'react';
import { sizedImage } from '../core/imageSize';

// Imagens só perto do ecrã (o Chromium 68 da TV ignora loading="lazy") e
// libertadas quando se afastam: com centenas de capas descodificadas a TV de
// 2020 ficava com ~20 MB livres e parava segundos a navegar (registo 0.28.1).
const watchers = new Map<Element, (near: boolean) => void>();
let io: IntersectionObserver | null = null;

function observer(): IntersectionObserver | null {
  if (io || typeof IntersectionObserver === 'undefined') return io;
  io = new IntersectionObserver(
    (entries) => {
      for (const e of entries) watchers.get(e.target)?.(e.isIntersecting);
    },
    { rootMargin: '360px 640px' },
  );
  return io;
}

/** true quando o elemento está à vista ou perto (um ecrã à volta). */
export function useNear(box: RefObject<Element>): boolean {
  const [near, setNear] = useState(() => observer() === null);
  useEffect(() => {
    const el = box.current;
    const o = observer();
    if (!el || !o) return;
    watchers.set(el, setNear);
    o.observe(el);
    return () => {
      o.unobserve(el);
      watchers.delete(el);
    };
  }, []);
  return near;
}

export function LazyImg({ src, width, className, style, onError }: { src: string; width: number; className?: string; style?: CSSProperties; onError?(): void }) {
  const box = useRef<HTMLSpanElement>(null);
  const near = useNear(box);
  return (
    <span ref={box} className={className} style={{ display: 'block', ...style }}>
      {near && <img src={sizedImage(src, width)} alt="" onError={onError} className="w-full h-full" style={{ objectFit: (style?.objectFit as CSSProperties['objectFit']) ?? 'cover', display: 'block' }} />}
    </span>
  );
}
