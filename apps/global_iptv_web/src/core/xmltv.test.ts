import { describe, expect, it } from 'vitest';
import { gzipSync, strToU8 } from 'fflate';
import { parseXmltv, parseXmltvTime, XmltvGuide } from './xmltv';
import { downloadXmltv } from './xmltvSource';
import type { XtreamClient } from './xtream';

const xml = `<?xml version="1.0" encoding="UTF-8"?>
<tv generator-info-name="teste">
  <channel id="RTP1.pt"><display-name lang="pt">RTP 1</display-name><display-name>RTP1 HD</display-name></channel>
  <channel id="sic.pt"><display-name>SIC</display-name></channel>
  <programme start="20261222200000 +0000" stop="20261222220000 +0000" channel="RTP1.pt">
    <title lang="pt">Futebol: Benfica &amp; Porto</title><desc>Jogo &quot;grande&quot;</desc>
  </programme>
  <programme start="20261222220000 +0100" stop="20261222230000 +0100" channel="RTP1.pt"><title><![CDATA[Telejornal]]></title></programme>
  <programme start="20261201100000 +0000" stop="20261201110000 +0000" channel="sic.pt"><title>Antigo</title></programme>
  <programme start="20261222210000 +0000" stop="20261222213000 +0000" channel="sic.pt"><title>Jornal da Noite</title></programme>
</tv>`;
const now = Date.UTC(2026, 11, 22, 21, 0);
const from = now - 24 * 3600000;
const to = now + 36 * 3600000;

describe('guia XMLTV', () => {
  it('lê horas com fuso', () => {
    expect(parseXmltvTime('20261222220000 +0100')).toBe(Date.UTC(2026, 11, 22, 21, 0));
    expect(parseXmltvTime('20261222220000 -0130')).toBe(Date.UTC(2026, 11, 22, 23, 30));
    expect(parseXmltvTime('202612222200')).toBe(Date.UTC(2026, 11, 22, 22, 0));
    expect(parseXmltvTime('lixo')).toBeNull();
  });

  it('lê aos bocados, descodifica e guarda só a janela', () => {
    const d = parseXmltv(xml, from, to);
    expect(d.programs['RTP1.pt'].map((r) => r[2])).toEqual(['Futebol: Benfica & Porto', 'Telejornal']);
    expect(d.programs['RTP1.pt'][0][3]).toBe('Jogo "grande"');
    expect(d.programs['sic.pt'].map((r) => r[2])).toEqual(['Jornal da Noite']);
  });

  it('encontra o canal pelo tvg-id ou pelo nome, e procura programas', () => {
    const g = new XmltvGuide(parseXmltv(xml, from, to));
    expect(g.idFor({ epgId: 'rtp1.PT', name: 'x' })).toBe('RTP1.pt');
    expect(g.idFor({ epgId: '', name: 'RTP1 HD' })).toBe('RTP1.pt');
    expect(g.idFor({ name: 'Canal sem guia' })).toBeNull();
    expect(g.programsFor({ name: 'SIC' })[0].title).toBe('Jornal da Noite');
    const hits = g.search('benfica', now);
    expect(hits).toHaveLength(1);
    expect(hits[0].xmltvId).toBe('RTP1.pt');
    expect(g.search('jornal noite', now).map((h) => h.program.title)).toEqual(['Jornal da Noite']);
    expect(g.search('jornal', now)).toHaveLength(2);
  });

  it('descarrega comprimido (.gz) aos bocados', async () => {
    const gz = gzipSync(strToU8(xml));
    const client = {
      fetchChunks: async (_u: string, on: (b: Uint8Array) => void) => {
        for (let i = 0; i < gz.length; i += 50) on(gz.subarray(i, i + 50));
      },
    } as unknown as XtreamClient;
    const d = await downloadXmltv(client, 'http://x/guia.xml.gz', now);
    expect(Object.keys(d.programs).sort()).toEqual(['RTP1.pt', 'sic.pt']);
  });
});
