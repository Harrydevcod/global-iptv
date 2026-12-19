import type { Engine } from '../core/storage';
import { AvPlayPlayer, avplayAvailable } from './avplay';
import { Html5Player } from './html5';
import type { Player } from './types';

export type { Player, PlayerEvents } from './types';

export function createPlayer(host: HTMLElement, engine: Engine): Player {
  const useAv = engine === 'avplay' || (engine === 'auto' && avplayAvailable());
  return useAv && avplayAvailable() ? new AvPlayPlayer(host) : new Html5Player(host);
}
