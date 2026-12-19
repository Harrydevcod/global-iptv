import './polyfills';
import './index.css';
import { createElement } from 'react';
import { createRoot } from 'react-dom/client';
import { App } from './App';
import { registerTvKeys } from './platform/platform';

registerTvKeys();
createRoot(document.getElementById('root')!).render(createElement(App));
