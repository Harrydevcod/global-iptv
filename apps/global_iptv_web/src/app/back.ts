import { useEffect, useRef } from 'react';

// Tecla Voltar: o ecrã mais recente que a quer trata-a primeiro
// (ex.: fechar a pré-visualização antes de sair do catálogo).
type Handler = () => boolean;
const handlers: { current: Handler }[] = [];

export function useBack(handler: Handler, active = true): void {
  const ref = useRef(handler);
  ref.current = handler;
  useEffect(() => {
    if (!active) return;
    const entry = { current: () => ref.current() };
    handlers.push(entry);
    return () => {
      const i = handlers.indexOf(entry);
      if (i >= 0) handlers.splice(i, 1);
    };
  }, [active]);
}

export function handleBack(): boolean {
  for (let i = handlers.length - 1; i >= 0; i--) if (handlers[i].current()) return true;
  return false;
}
