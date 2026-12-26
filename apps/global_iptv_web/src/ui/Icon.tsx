import { icons, type IconName } from './icons';

export function Icon({ name, size = 24, className = '', style }: { name: IconName; size?: number; className?: string; style?: React.CSSProperties }) {
  return (
    <span
      className={`icon inline-block flex-none ${className}`}
      style={{ width: size, height: size, ...style }}
      dangerouslySetInnerHTML={{ __html: icons[name] }}
    />
  );
}
