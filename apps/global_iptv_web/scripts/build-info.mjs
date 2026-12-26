// Número e commit da versão, iguais no app.js, no loader.js e no manifesto.
// Número = hora do commit (segundos), por isso cresce sempre.
import { execSync } from 'node:child_process';

function git(cmd) {
  try {
    return execSync(`git ${cmd}`, { stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim();
  } catch {
    return '';
  }
}

export const build = Number(process.env.GIPTV_BUILD || git('log -1 --format=%ct') || 0);
export const commit = (process.env.GITHUB_SHA || git('rev-parse HEAD') || 'local').slice(0, 7);
