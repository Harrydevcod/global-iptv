import { describe, expect, it } from 'vitest';
import { newer, parseChangelog, releasesSince } from './changelog';

const text = '# T\n\n## 0.3.0\n- c\n\n## 0.2.10\n- b1\n- b2\n## 0.2.0\n- a\n';

describe('novidades', () => {
  it('lê as secções e compara versões', () => {
    const r = parseChangelog(text);
    expect(r.map((x) => x.version)).toEqual(['0.3.0', '0.2.10', '0.2.0']);
    expect(r[1].notes).toEqual(['b1', 'b2']);
    expect(newer('0.10.0', '0.9.0')).toBe(true);
    expect(newer('0.2.0', '0.2.0')).toBe(false);
    expect(releasesSince('0.2.0', '0.3.0', r).map((x) => x.version)).toEqual(['0.3.0', '0.2.10']);
  });
});
