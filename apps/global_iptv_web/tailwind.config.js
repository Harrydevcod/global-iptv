/** @type {import('tailwindcss').Config} */
// Atenção: as TVs de 2020 usam Chromium 68. Não usar `gap` em flex
// (usar space-x/space-y), `inset-*` nem `aspect-*`.
export default {
  content: ['./index.html', './src/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        ink: { 950: '#05070d', 900: '#0a0f1c', 800: '#111a2e', 700: '#1a2540' },
        brand: { DEFAULT: '#1e6bff', 400: '#4d8bff' },
        accent: { DEFAULT: '#ff7a1a', 400: '#ff9a4d' },
      },
      fontFamily: { sans: ['"Samsung One"', '"LG Smart"', 'Roboto', 'Arial', 'sans-serif'] },
    },
  },
  // `inset` fica ligado por causa de top-/left-/bottom-*, mas não usar as classes inset-*.
  corePlugins: { aspectRatio: false, gap: false },
};
