import { describe, expect, it } from 'vitest';
import { channelBaseName, lowerVersion, pickVersion } from './quality';

const c = (id: string, name: string) => ({ id, name });
const all = [c('1', 'PT| SPORT TV 1 HD'), c('2', 'PT| Sport TV 1 FHD'), c('3', 'PT| SPORT TV 1 SD'), c('4', 'PT| SPORT TV 2 HD'), c('5', 'PT| SPORT TV 1 4K HEVC')];

describe('versões dos canais', () => {
  it('nome-base sem qualidade', () => {
    expect(channelBaseName('PT| SPORT TV 1 FHD')).toBe(channelBaseName('PT| Sport TV 1 HD'));
    expect(channelBaseName('PT| SPORT TV 1 HD')).not.toBe(channelBaseName('PT| SPORT TV 2 HD'));
  });
  it('automática, como escolhido e poupar dados', () => {
    expect(pickVersion(all[0], all, 'auto').id).toBe('2'); // até FHD
    expect(pickVersion(all[4], all, 'auto').id).toBe('5'); // 4K só se escolhido
    expect(pickVersion(all[0], all, 'chosen').id).toBe('1');
    expect(pickVersion(all[1], all, 'saver').id).toBe('1');
    expect(pickVersion(all[3], all, 'auto').id).toBe('4');
  });
  it('desce uma versão quando a rede não aguenta', () => {
    expect(lowerVersion(all[4], all[0], all)?.id).toBe('2');
    expect(lowerVersion(all[2], all[0], all)).toBeNull();
  });
});
