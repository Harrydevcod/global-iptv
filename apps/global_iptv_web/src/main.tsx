import './polyfills';
import { installErrorLog } from './core/errorLog';
import './index.css';
import { resumeRemoteLog } from './core/remoteLog';
import { createElement } from 'react';
import { createRoot } from 'react-dom/client';
import { App } from './App';
import { registerTvKeys } from './platform/platform';
import { startNavigation } from './ui/focus';
import { fitToScreen } from './ui/scale';

// Teclas que ficaram mais de 0,8 s na fila (a TV estava ocupada a abrir ou a
// fechar um vídeo): descartadas, senão um 2.º OK/Return carregado por
// impaciência abria ou fechava outra coisa logo a seguir. Números passam.
window.addEventListener(
  'keydown',
  (e) => {
    const waited = performance.now() - e.timeStamp;
    if (e.timeStamp > 0 && e.timeStamp < 1e12 && waited > 800 && !(e.keyCode >= 48 && e.keyCode <= 57)) {
      e.stopImmediatePropagation();
      e.preventDefault();
    }
  },
  true,
);
registerTvKeys();
startNavigation();
const root = document.getElementById('root')!;
fitToScreen(root);
installErrorLog();
resumeRemoteLog();
createRoot(root).render(createElement(App));
