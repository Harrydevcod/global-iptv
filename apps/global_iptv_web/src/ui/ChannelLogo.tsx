import { useRef, useState } from 'react';
import { useNear } from './LazyImg';
import { Icon } from './Icon';
import type { IconName } from './icons';

// Tons para as iniciais dos canais sem logótipo: escuros, para o texto claro
// se ler bem, e sempre o mesmo tom para o mesmo canal.
const TONES = ['var(--c-mono-1)', 'var(--c-mono-2)', 'var(--c-mono-3)', 'var(--c-mono-4)', 'var(--c-mono-5)', 'var(--c-mono-6)'];

/** "RTP África" → "RA", "Sport TV 1 HD" → "ST1", "TCV" → "TCV". */
export function monogram(name: string): string {
  const clean = name.replace(/^[^\p{L}\p{N}]*([A-Za-z]{2,3}\s*[|:\-–])\s*/u, '').replace(/\b(HD|FHD|UHD|4K|SD|HEVC|H265)\b/gi, '').trim();
  const words = clean.split(/\s+/).filter(Boolean);
  if (!words.length) return '';
  if (words.length === 1) return words[0].slice(0, 3).toUpperCase();
  // Sigla em maiúsculas no início ("RTP 1", "RTP África"): fica a sigla, e o número se houver.
  if (/^[A-Z0-9]{2,4}$/.test(words[0])) return (words[0] + (/^\d+$/.test(words[1]) ? words[1] : '')).slice(0, 4);
  return words
    .slice(0, 3)
    .map((w) => (/^\d+$/.test(w) ? w : w.charAt(0)))
    .join('')
    .slice(0, 3)
    .toUpperCase();
}

function toneOf(name: string): string {
  let h = 0;
  for (let i = 0; i < name.length; i++) h = (h * 31 + name.charCodeAt(i)) | 0;
  return TONES[Math.abs(h) % TONES.length];
}

/**
 * Logótipo do canal. Sem imagem (ou se falhar): as iniciais do canal num
 * quadrado de cor própria, para as linhas não ficarem todas iguais.
 */
export function ChannelLogo({ url, size = 40, fallback = 'live_tv', name }: { url?: string; size?: number; fallback?: IconName; name?: string }) {
  const [failed, setFailed] = useState(false);
  if (!url || failed) {
    const mono = name ? monogram(name) : '';
    if (mono) {
      return (
        <span
          className="flex-none flex items-center justify-center rounded-lg font-bold text-ink tabular"
          style={{ width: size, height: size, background: toneOf(name!), fontSize: Math.round(size * (mono.length > 2 ? 0.3 : 0.36)) }}
        >
          {mono}
        </span>
      );
    }
    return (
      <span className="flex-none flex items-center justify-center" style={{ width: size, height: size }}>
        <Icon name={fallback} size={size * 0.6} style={{ color: 'var(--c-primary)' }} />
      </span>
    );
  }
  return (
    <span className="flex-none flex items-center justify-center overflow-hidden rounded-md" style={{ width: size, height: size }}>
      <LazyLogo url={url} size={size} onError={() => setFailed(true)} />
    </span>
  );
}

/** Logótipo só perto do ecrã (listas de canais com centenas de linhas). */
function LazyLogo({ url, size, onError }: { url: string; size: number; onError(): void }) {
  const box = useRef<HTMLSpanElement>(null);
  const near = useNear(box);
  return (
    <span ref={box} className="flex items-center justify-center" style={{ width: size, height: size }}>
      {near && <img src={url} alt="" onError={onError} style={{ maxWidth: size, maxHeight: size }} />}
    </span>
  );
}
