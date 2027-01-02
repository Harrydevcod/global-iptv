import { tierColor, tierOf } from '../core/quality';

/** Selo SD/HD/FHD/4K tirado do nome (lib/tv/quality_badge.dart). */
export function QualityBadge({ title }: { title: string }) {
  const tier = tierOf(title);
  if (!tier) return null;
  const c = tierColor[tier];
  return (
    <span className="ml-2 flex-none rounded px-[5px] text-[11px] font-extrabold leading-[16px]" style={{ border: `1.5px solid ${c}`, color: c }}>
      {tier}
    </span>
  );
}
