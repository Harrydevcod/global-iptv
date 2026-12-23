/** @type {import('tailwindcss').Config} */
// Marca: azul + laranja em escuro (decidido 2026-12-22). Medidas iguais à
// app Flutter (Android TV). O ecrã é desenhado a
// 1280x720 e ampliado 1,5x para 1920x1080 (como o Android TV em 240 dpi).
// Atenção: as TVs de 2020 usam Chromium 68. Não usar `gap` em flex
// (usar space-x/space-y), classes inset-* nem aspect-*.
export default {
  content: ['./index.html', './src/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        bg: 'var(--c-bg)',
        surface: { DEFAULT: 'var(--c-surface)', focus: 'var(--c-surface-focus)', bar: 'var(--c-surface-bar)' },
        primary: { DEFAULT: 'var(--c-primary)', container: 'var(--c-primary-container)', dim: 'var(--c-primary-dim)', fill: 'var(--c-primary-fill)' },
        accent: { DEFAULT: 'var(--c-accent)', soft: 'var(--c-accent-soft)' },
        muted: 'var(--c-muted)',
        ink: 'var(--c-ink)',
        outline: 'var(--c-outline)',
        line: 'var(--c-white-10)',
      },
      fontFamily: { sans: ['Noto Sans', 'Arial', 'sans-serif'] },
    },
  },
  corePlugins: { aspectRatio: false, gap: false },
};
