import { useState } from 'react';
import { Icon } from './Icon';
import type { IconName } from './icons';

/** Logótipo do canal; sem imagem (ou se falhar), o ícone roxo da app. */
export function ChannelLogo({ url, size = 40, fallback = 'live_tv' }: { url?: string; size?: number; fallback?: IconName }) {
  const [failed, setFailed] = useState(false);
  if (!url || failed) {
    return (
      <span className="flex-none flex items-center justify-center" style={{ width: size, height: size }}>
        <Icon name={fallback} size={size * 0.6} style={{ color: 'var(--c-primary)' }} />
      </span>
    );
  }
  return (
    <span className="flex-none flex items-center justify-center overflow-hidden rounded-md" style={{ width: size, height: size }}>
      <img src={url} alt="" loading="lazy" onError={() => setFailed(true)} style={{ maxWidth: size, maxHeight: size }} />
    </span>
  );
}
