import { describe, expect, it } from 'vitest';
import { createPrivateKey, createPublicKey, generateKeyPairSync, sign } from 'node:crypto';
import * as ed from '@noble/ed25519';
import { sha512 } from '@noble/hashes/sha2.js';
import { SHELL_VERSION, b64ToBytes, parseManifest, signedMessage, wanted, type UpdateManifest } from './shared';

ed.hashes.sha512 = sha512;

const m = (build: number, shell = SHELL_VERSION): UpdateManifest => ({ build, version: '0.2.0', commit: 'abc1234', file: `app-${build}.js`, size: 3, sig: '', shell });

describe('atualização da app na TV', () => {
  it('a assinatura feita no CI (Node) é aceite pela TV (noble) e só para aquele número', () => {
    const { privateKey, publicKey } = generateKeyPairSync('ed25519');
    // Mesmo caminho do scripts/publish-update.mjs: semente → PKCS#8.
    const seed = privateKey.export({ format: 'der', type: 'pkcs8' }).subarray(-32);
    const key = createPrivateKey({ key: Buffer.concat([Buffer.from('302e020100300506032b657004220420', 'hex'), seed]), format: 'der', type: 'pkcs8' });
    const pub = b64ToBytes(createPublicKey(key).export({ format: 'der', type: 'spki' }).subarray(-32).toString('base64'));
    expect(Buffer.from(pub)).toEqual(publicKey.export({ format: 'der', type: 'spki' }).subarray(-32));

    const code = new TextEncoder().encode('console.log("olá")');
    const head = Buffer.from('giptv-tizen:1700000000:0.2.0\n');
    const sig = b64ToBytes(sign(null, Buffer.concat([head, Buffer.from(code)]), key).toString('base64'));
    expect(ed.verify(sig, signedMessage(1700000000, '0.2.0', code), pub)).toBe(true);
    // Mesmo código com outro número ou outra versão: recusado.
    expect(ed.verify(sig, signedMessage(1800000000, '0.2.0', code), pub)).toBe(false);
    expect(ed.verify(sig, signedMessage(1700000000, '0.3.0', code), pub)).toBe(false);
    // Código mexido: recusado.
    const evil = new TextEncoder().encode('console.log("olé")');
    expect(ed.verify(sig, signedMessage(1700000000, '0.2.0', evil), pub)).toBe(false);
  });

  it('só descarrega versões mais novas, não marcadas como más e que o carregador aguenta', () => {
    expect(wanted(m(200), 100, 0, 0)).toBe(true);
    expect(wanted(m(100), 100, 0, 0)).toBe(false);
    expect(wanted(m(200), 100, 200, 0)).toBe(false);
    expect(wanted(m(200), 100, 0, 200)).toBe(false);
    expect(wanted(m(200, SHELL_VERSION + 1), 100, 0, 0)).toBe(false);
  });

  it('recusa manifestos estranhos', () => {
    expect(parseManifest(m(5))).not.toBeNull();
    expect(parseManifest({ ...m(5), file: '../x.js' })).toBeNull();
    expect(parseManifest({ ...m(5), build: '5' })).toBeNull();
    expect(parseManifest(null)).toBeNull();
  });
});
