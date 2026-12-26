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
// Só se descarta a REPETIÇÃO: a 1.ª tecla de um bloqueio passa sempre (senão o
// OK ou a seta que abre as opções perdia-se e o painel "às vezes não abria").
let prevKey = 0;
let prevAt = -1e9;
window.addEventListener(
  'keydown',
  (e) => {
    const ts = e.timeStamp;
    const valid = ts > 0 && ts < 1e12;
    const waited = valid ? performance.now() - ts : 0;
    const repeat = valid && e.keyCode === prevKey && ts - prevAt < 1500;
    prevKey = e.keyCode;
    prevAt = valid ? ts : -1e9;
    if (waited > 800 && repeat && !(e.keyCode >= 48 && e.keyCode <= 57)) {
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
