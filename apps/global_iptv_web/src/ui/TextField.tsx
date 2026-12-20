import { useEffect, useRef, useState } from 'react';
import { editing, useTv } from './focus';
import { IconButton } from './Button';
import { Icon } from './Icon';
import type { IconName } from './icons';
import { tr } from '../i18n';

/**
 * Campo de texto para o comando: OK abre o teclado da TV; Concluído, OK,
 * cima ou baixo fecham-no e seguem para o campo seguinte.
 */
export function TextField({
  label,
  value,
  onChange,
  type = 'text',
  icon,
  focusKey,
  onSubmit,
  maxLength,
  pill,
  dense,
}: {
  label: string;
  value: string;
  onChange(v: string): void;
  type?: string;
  icon?: IconName;
  focusKey?: string;
  onSubmit?: () => void;
  maxLength?: number;
  pill?: boolean;
  dense?: boolean;
}) {
  const input = useRef<HTMLInputElement>(null);
  const [typing, setTyping] = useState(false);
  const { ref, focused } = useTv<HTMLDivElement>({
    focusKey,
    onEnterPress: () => {
      editing.start();
      setTyping(true);
      input.current?.focus();
    },
  });
  const typingRef = useRef(false);
  typingRef.current = typing;
  // Se o ecrã fechar com o teclado aberto, a navegação volta a funcionar.
  useEffect(() => () => {
    if (typingRef.current) editing.stop();
  }, []);
  const finish = (direction?: 'up' | 'down') => {
    setTyping(false);
    input.current?.blur();
    editing.stop(direction);
  };
  const floating = !!value || typing;
  const active = focused || typing;
  return (
    <div ref={ref} onClick={() => input.current?.focus()} className={`relative ${dense ? 'h-12' : 'h-14'} ${pill ? 'rounded-full' : 'rounded'}`} style={{ border: active ? '2px solid #fff' : '1px solid #cac4d0', boxShadow: typing ? '0 0 0 2px #a77cff' : undefined }}>
      {icon && <Icon name={icon} size={24} className="absolute left-3 top-1/2 -translate-y-1/2 text-[#e6e1e5]" />}
      {!icon && floating && <span className="absolute left-3 -top-2 px-1 text-[12px] bg-bg" style={{ color: active ? '#fff' : '#cac4d0' }}>{label}</span>}
      <input
        ref={input}
        type={type}
        value={value}
        maxLength={maxLength}
        autoComplete="off"
        spellCheck={false}
        placeholder={icon || !floating ? label : ''}
        onChange={(e) => onChange(e.target.value)}
        onFocus={() => {
          editing.start();
          setTyping(true);
        }}
        onBlur={() => {
          if (typing) finish();
        }}
        onKeyDown={(e) => {
          // A tecla não pode chegar à navegação (senão abria logo o campo seguinte).
          if (e.keyCode === 13 || e.keyCode === 65376 /* Concluído (Tizen) */) {
            e.preventDefault();
            e.stopPropagation();
            finish('down');
            onSubmit?.();
          } else if (e.keyCode === 38 || e.keyCode === 40) {
            e.preventDefault();
            e.stopPropagation();
            finish(e.keyCode === 38 ? 'up' : 'down');
          } else if (e.keyCode === 65385 /* Cancelar (Tizen) */ || e.keyCode === 10009 || e.keyCode === 27) {
            e.preventDefault();
            e.stopPropagation();
            finish();
          }
        }}
        className={`w-full h-full bg-transparent outline-none text-[16px] text-white placeholder-[#cac4d0] ${icon ? 'pl-12' : 'pl-4'} pr-4`}
      />
    </div>
  );
}

/**
 * Palavra-passe com botão de olho (seta direita a partir da caixa): mostra ou
 * esconde o texto. Começa sempre escondida.
 */
export function PasswordField({ label, value, onChange, onSubmit, focusKey }: { label: string; value: string; onChange(v: string): void; onSubmit?: () => void; focusKey?: string }) {
  const [shown, setShown] = useState(false);
  return (
    <div className="flex items-center">
      <div className="flex-1 min-w-0">
        <TextField focusKey={focusKey} label={label} type={shown ? 'text' : 'password'} value={value} onChange={onChange} onSubmit={onSubmit} />
      </div>
      <div className="ml-2 flex-none">
        <IconButton
          focusKey={focusKey ? `${focusKey}-eye` : undefined}
          icon={shown ? 'visibility_off' : 'visibility'}
          title={shown ? tr('Esconder palavra-passe') : tr('Mostrar palavra-passe')}
          onPress={() => setShown(!shown)}
        />
      </div>
    </div>
  );
}
