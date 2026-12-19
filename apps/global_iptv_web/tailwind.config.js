/** @type {import('tailwindcss').Config} */
// Cores e medidas iguais à app Flutter (Android TV). O ecrã é desenhado a
// 1280x720 e ampliado 1,5x para 1920x1080 (como o Android TV em 240 dpi).
// Atenção: as TVs de 2020 usam Chromium 68. Não usar `gap` em flex
// (usar space-x/space-y), classes inset-* nem aspect-*.
export default {
  content: ['./index.html', './src/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        bg: '#090e1c',
        surface: { DEFAULT: '#151b2d', focus: '#222b45', bar: '#1b2033' },
        primary: { DEFAULT: '#a77cff', container: '#3b2f63', dim: '#7d5fc4' },
        accent: { DEFAULT: '#ff9800', soft: '#ffb74d' },
        muted: '#b6bfd3',
        outline: '#938f99',
        line: 'rgba(255,255,255,0.13)',
      },
      fontFamily: { sans: ['Roboto', 'Arial', 'sans-serif'] },
    },
  },
  corePlugins: { aspectRatio: false, gap: false },
};
