import { useEffect, useRef, useState } from 'react';
import { editing, useTv } from './focus';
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
  reveal,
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
  /** Palavra-passe com olho dentro da caixa (seta direita escolhe o olho, OK mostra/esconde). */
  reveal?: boolean;
}) {
  const input = useRef<HTMLInputElement>(null);
  const [typing, setTyping] = useState(false);
  const [shown, setShown] = useState(false);
  const [onEye, setOnEye] = useState(false);
  const { ref, focused } = useTv<HTMLDivElement>({
    focusKey,
    onEnterPress: () => {
      if (reveal && onEye) return setShown((v) => !v);
      editing.start();
      setTyping(true);
      input.current?.focus();
    },
    onArrowPress: (dir) => {
      if (!reveal) return true;
      if (dir === 'right' && !onEye) {
        setOnEye(true);
        return false;
      }
      if (dir === 'left' && onEye) {
        setOnEye(false);
        return false;
      }
      setOnEye(false);
      return true;
    },
    onBlur: () => setOnEye(false),
  });
  const eyeActive = reveal && focused && onEye;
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
  const active = (focused && !eyeActive) || typing;
  return (
    <div ref={ref} onClick={() => input.current?.focus()} className={`relative ${dense ? 'h-12' : 'h-14'} ${pill ? 'rounded-full' : 'rounded'}`} style={{ border: active ? '2px solid var(--c-white)' : '1px solid var(--c-field)', boxShadow: typing ? '0 0 0 2px var(--c-primary)' : undefined }}>
      {icon && <Icon name={icon} size={24} className="absolute left-3 top-1/2 -translate-y-1/2 text-[var(--c-ink)]" />}
      {!icon && floating && <span className="absolute left-3 -top-2 px-1 text-[12px] bg-bg" style={{ color: active ? 'var(--c-white)' : 'var(--c-dim)' }}>{label}</span>}
      <input
        ref={input}
        type={reveal ? (shown ? 'text' : 'password') : type}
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
        className={`w-full h-full bg-transparent outline-none text-[16px] text-white placeholder-[var(--c-dim)] ${icon ? 'pl-12' : 'pl-4'} ${reveal ? 'pr-14' : 'pr-4'}`}
      />
      {reveal && (
        <div
          title={shown ? tr('Esconder palavra-passe') : tr('Mostrar palavra-passe')}
          onMouseDown={(e) => e.preventDefault()}
          onClick={(e) => {
            e.stopPropagation();
            setShown((v) => !v);
          }}
          className="absolute right-2 top-1/2 -translate-y-1/2 w-10 h-10 rounded-full flex items-center justify-center"
          style={{ color: 'var(--c-ink)', background: eyeActive ? 'var(--c-primary-35)' : undefined, boxShadow: eyeActive ? '0 0 0 3px var(--c-white)' : undefined }}
        >
          <Icon name={shown ? 'visibility_off' : 'visibility'} size={24} />
        </div>
      )}
    </div>
  );
}

