import { useApp } from '../app/state';
import { video } from '../player';
import { Button, Segmented } from './Button';
import { Icon } from './Icon';
import { tr } from '../i18n';

/** Segmentos TV/Filmes/Séries e "Atualizar agora" (topo do conteúdo). */
export function CatalogTopBar({ tab, onRefresh, updated }: { tab: 0 | 1 | 2; onRefresh?: () => void; updated?: string }) {
  const app = useApp();
  return (
    <div className="flex items-center">
      <Segmented<0 | 1 | 2>
        className="w-[380px]"
        focusPrefix="tab"
        value={tab}
        onChange={(v) => {
          if (v === tab) return;
          video.stop();
          app.replace({ name: 'catalog', tab: v });
        }}
        options={[
          { value: 0, label: tr('TV em direto') },
          { value: 1, label: tr('Filmes') },
          { value: 2, label: tr('Séries') },
        ]}
      />
      <div className="w-4" />
      {onRefresh && <Button variant="text" icon="refresh" label={tr('Atualizar agora')} onPress={onRefresh} />}
      <div className="flex-1" />
      {updated && <span className="text-[13px] text-muted">{updated}</span>}
    </div>
  );
}

/** Erro ao carregar, com o que fazer e "Tentar novamente" (CatalogErrorView). */
export function ErrorCard({ message, onRetry }: { message: string; onRetry(): void }) {
  return (
    <div className="flex-1 flex items-center justify-center">
      <div className="w-[460px] rounded-[14px] bg-surface p-6">
        <Icon name="error_outline" size={32} style={{ color: 'var(--c-danger)' }} />
        <div className="mt-3 text-[18px] font-bold">{tr('Não foi possível carregar')}</div>
        <div className="mt-2 text-[14px] text-muted">{message}</div>
        <div className="mt-5">
          <Button focusKey="retry" icon="refresh" label={tr('Tentar novamente')} onPress={onRetry} />
        </div>
      </div>
    </div>
  );
}
