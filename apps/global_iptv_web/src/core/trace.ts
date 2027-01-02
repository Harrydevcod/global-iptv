// Medição de passos lentos (só quando "Enviar registo para o PC" está ligado).
// Sem dependências, para o leitor poder usar sem ciclos de importação.
type Sink = (step: string, ms: number, extra?: Record<string, unknown>) => void;
let sink: Sink | null = null;

export const setTraceSink = (s: Sink | null): void => {
  sink = s;
};

/** Corre fn e, se o registo estiver ligado, envia quanto tempo levou. */
export function timed<T>(step: string, fn: () => T): T {
  if (!sink) return fn();
  const t0 = performance.now();
  try {
    return fn();
  } finally {
    sink(step, Math.round(performance.now() - t0));
  }
}

export const traceMark = (step: string, ms = 0, extra?: Record<string, unknown>): void => sink?.(step, ms, extra);
