import './polyfills';
import { installErrorLog } from './core/errorLog';
import './index.css';
import { createElement } from 'react';
import { createRoot } from 'react-dom/client';
import { App } from './App';
import { registerTvKeys } from './platform/platform';
import { startNavigation } from './ui/focus';
import { fitToScreen } from './ui/scale';

registerTvKeys();
startNavigation();
const root = document.getElementById('root')!;
fitToScreen(root);
installErrorLog();
createRoot(root).render(createElement(App));
