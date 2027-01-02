import type { ReactNode } from 'react';
import { IconButton } from './Button';

/** Barra do topo Material 3 (56 dp) com Voltar. */
export function AppBar({ title, onBack, actions }: { title: string; onBack?: () => void; actions?: ReactNode }) {
  return (
    <div className="h-14 flex items-center bg-surface-bar px-1 flex-none">
      {onBack && <IconButton icon="arrow_back" onPress={onBack} />}
      <span className={`text-[22px] ${onBack ? 'ml-2' : 'ml-3'} ellipsis`}>{title}</span>
      <div className="flex-1" />
      {actions}
    </div>
  );
}
