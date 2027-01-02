import { useState } from 'react';
import { useApp } from '../app/state';
import { useBack } from '../app/back';
import { libraryKey } from '../core/library';
import type { Profile } from '../core/profiles';
import { progressKey } from '../core/progress';
import { Button, Segmented } from '../ui/Button';
import { FocusContext, setFocus, useInitialFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import { TextField } from '../ui/TextField';
import { tr } from '../i18n';

// "Quem está a ver?" (lib/tv/profiles_screen.dart).

function ProfileTile({ p, active, managing, onPress, focusKey }: { p: Profile; active: boolean; managing: boolean; onPress(): void; focusKey?: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div ref={ref} onClick={onPress} className="flex flex-col items-center mx-4" style={{ width: 140 }}>
      <div
        className="relative w-[120px] h-[120px] rounded-2xl flex items-center justify-center text-[52px] font-extrabold"
        style={{
          background: p.color,
          transform: focused ? 'scale(1.06)' : undefined,
          transition: 'transform 120ms',
          boxShadow: focused ? '0 0 0 3px var(--c-white), 0 12px 28px -8px var(--c-accent-70)' : undefined,
        }}
      >
        {p.kids ? <Icon name="sports_soccer" size={56} /> : p.name.trim().charAt(0).toUpperCase()}
        {managing && (
          <div className="absolute left-0 top-0 w-full h-full rounded-2xl flex items-center justify-center" style={{ background: 'var(--c-black-55)' }}>
            <Icon name="close" size={48} />
          </div>
        )}
      </div>
      <div className={`mt-3 text-[18px] ellipsis max-w-full ${focused || active ? 'text-white font-bold' : 'text-muted'}`}>{p.name}</div>
      <div className="h-5 text-[13px] text-accent">{p.kids ? 'Crianças' : active ? 'Ativo' : ''}</div>
    </div>
  );
}

function AddTile({ onPress }: { onPress(): void }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey: 'profile-add', onEnterPress: onPress });
  return (
    <div ref={ref} onClick={onPress} className="flex flex-col items-center mx-4" style={{ width: 140 }}>
      <div className="w-[120px] h-[120px] rounded-2xl flex items-center justify-center" style={{ border: '2px dashed var(--c-outline)', boxShadow: focused ? '0 0 0 3px var(--c-white)' : undefined }}>
        <Icon name="add" size={56} />
      </div>
      <div className={`mt-3 text-[18px] ${focused ? 'text-white font-bold' : 'text-muted'}`}>{tr('Adicionar')}</div>
      <div className="h-5" />
    </div>
  );
}

export function Profiles() {
  const app = useApp();
  const [managing, setManaging] = useState(false);
  const [adding, setAdding] = useState(false);
  const [name, setName] = useState('');
  const [kids, setKids] = useState(0);
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });
  useInitialFocus(`profile-${app.profile.id}`);
  useBack(() => {
    if (adding) {
      setAdding(false);
      setTimeout(() => setFocus('profile-add'), 0);
      return true;
    }
    if (managing) {
      setManaging(false);
      return true;
    }
    return false;
  });

  const list = app.profiles.profiles;
  const pick = (p: Profile) => {
    if (managing) {
      if (list.length <= 1) return app.toast(tr('Tem de ficar pelo menos um perfil.'));
      app.profiles.remove(p.id, (scoped) => {
        const account = app.client?.accountKey;
        if (!account) return;
        try {
          localStorage.removeItem(libraryKey(scoped(account)));
          localStorage.removeItem(progressKey(scoped(account)));
        } catch {
          // segue
        }
      });
      app.toast(tr('Perfil {0} removido.', p.name));
      return;
    }
    app.profiles.choose(p.id);
    app.back();
  };

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="w-full h-full flex flex-col items-center justify-center">
        <div className="text-[34px] font-bold">{managing ? tr('Remover perfis') : tr('Quem está a ver?')}</div>
        <div className="mt-2 text-[15px] text-muted">
          {managing ? tr('OK num perfil remove-o (com os favoritos e o histórico dele).') : tr('Cada perfil tem os seus favoritos, recentes e "continuar a ver".')}
        </div>
        {adding ? (
          <div className="mt-10 w-[460px]">
            <TextField focusKey="profile-name" label={tr('Nome do perfil')} value={name} onChange={setName} maxLength={24} />
            <div className="mt-4 flex items-center">
              <span className="flex-1 text-[15px]">{tr('Tipo')}</span>
              <Segmented<number>
                className="w-[260px]"
                value={kids}
                onChange={setKids}
                options={[
                  { value: 0, label: tr('Normal') },
                  { value: 1, label: tr('Crianças') },
                ]}
              />
            </div>
            <div className="mt-2 text-[13px] text-muted">{tr('O perfil Crianças só mostra categorias infantis.')}</div>
            <div className="mt-6 flex">
              <Button
                focusKey="profile-save"
                icon="check"
                label={tr('Guardar')}
                onPress={() => {
                  const p = app.profiles.add(name, kids === 1);
                  setAdding(false);
                  setName('');
                  setKids(0);
                  setTimeout(() => setFocus(`profile-${p.id}`), 0);
                }}
              />
              <div className="w-3" />
              <Button variant="outlined" label={tr('Cancelar')} onPress={() => setAdding(false)} />
            </div>
          </div>
        ) : (
          <>
            <div className="mt-10 flex">
              {list.map((p) => (
                <ProfileTile key={p.id} focusKey={`profile-${p.id}`} p={p} active={p.id === app.profile.id} managing={managing} onPress={() => pick(p)} />
              ))}
              {!managing && list.length < 6 && (
                <AddTile
                  onPress={() => {
                    setAdding(true);
                    setTimeout(() => setFocus('profile-name'), 0);
                  }}
                />
              )}
            </div>
            <div className="mt-10">
              <Button variant="outlined" icon={managing ? 'check' : 'edit'} label={managing ? tr('Concluído') : tr('Gerir perfis')} onPress={() => setManaging(!managing)} />
            </div>
          </>
        )}
      </div>
    </FocusContext.Provider>
  );
}
