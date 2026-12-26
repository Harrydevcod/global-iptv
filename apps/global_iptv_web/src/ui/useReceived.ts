import { useEffect, useState } from 'react';
import { onReceived } from '../core/xtream';

/** Texto "12,3 MB recebidos" enquanto um catálogo grande chega; '' quando parado. */
export function useReceivedLabel(fmt: (mb: string) => string): string {
  const [n, setN] = useState(0);
  useEffect(() => onReceived((b) => setN(b < 0 ? 0 : b)), []);
  if (n < 200_000) return '';
  return fmt((n / 1_000_000).toFixed(1).replace('.', ','));
}
