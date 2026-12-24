// Definições > Chaves de API: um só sítio para as chaves (cifradas na TV).
// Escreve-se (ou envia-se do telemóvel) e a app reconhece de que serviço é,
// testa-a e mostra só os 4 últimos caracteres.
import { useEffect, useState } from 'react';
import { useApp } from '../app/state';
import {
  checkKey,
  getKey,
  keyKinds,
  loadVault,
  maskKey,
  onVaultChange,
  placeKey,
  setKey,
  setPreferredAi,
  type AiKind,
  type KeyKind,
  type KeyVault,
} from '../core/apiKeys';
import { loginRelay } from '../core/phoneLogin';
import { tr } from '../i18n';
import { defaultFetcher } from '../subtitles/online';
import { parsePhoneKeys } from '../subtitles/phone';
import { Button, Segmented } from '../ui/Button';
import { Icon } from '../ui/Icon';
import { TextField } from '../ui/TextField';
import { PhonePanel } from './PhoneLoginPanel';

const RECHECK_MS = 7 * 24 * 3600 * 1000;

const info: Record<KeyKind, { name: string; use: () => string; where: string }> = {
  gemini: { name: 'Google Gemini', use: () => tr('IA: traduzir legendas, descrições e resumos'), where: 'aistudio.google.com' },
  groq: { name: 'Groq', use: () => tr('IA: traduzir legendas, descrições e resumos'), where: 'console.groq.com' },
  tmdb: { name: 'TMDB', use: () => tr('Títulos, descrições e géneros na sua língua'), where: 'themoviedb.org' },
  opensubtitles: { name: 'OpenSubtitles', use: () => tr('Procurar legendas no leitor'), where: 'opensubtitles.com' },
  subdl: { name: 'SubDL', use: () => tr('Procurar legendas no leitor'), where: 'subdl.com' },
};

const kindName = (k: KeyKind): string => info[k].name;

function ago(at: number): string {
  const m = Math.round((Date.now() - at) / 60000);
  if (m < 2) return tr('agora mesmo');
  if (m < 60) return tr('há {0} min', m);
  const h = Math.round(m / 60);
  if (h < 48) return tr('há {0} h', h);
  return tr('há {0} dias', Math.round(h / 24));
}

function statusText(v: KeyVault, k: KeyKind): { text: string; tone: 'ok' | 'bad' | 'muted' } {
  const key = v.keys[k];
  if (!key) return { text: tr('Sem chave. Grátis em {0}.', info[k].where), tone: 'muted' };
  const c = v.checks[k];
  if (!c) return { text: `${maskKey(key)} · ${tr('por testar')}`, tone: 'muted' };
  if (c.ok === true) return { text: `${maskKey(key)} · ${tr('válida')} (${ago(c.at)})`, tone: 'ok' };
  if (c.ok === false) return { text: `${maskKey(key)} · ${tr('recusada pelo serviço')}`, tone: 'bad' };
  return { text: `${maskKey(key)} · ${tr('não deu para testar da última vez')}`, tone: 'muted' };
}

export function useVault(): KeyVault {
  const [v, setV] = useState(loadVault);
  useEffect(() => onVaultChange(() => setV(loadVault())), []);
  return v;
}

/** Resultado de guardar uma chave, em texto para o aviso. */
export function placedText(r: { kind: KeyKind | null; ok?: boolean }): string {
  if (!r.kind) return tr('Nenhum serviço aceitou esta chave. Confirme se está completa.');
  if (r.ok === true) return tr('Chave do {0} guardada e válida.', kindName(r.kind));
  if (r.ok === false) return tr('Chave do {0} guardada, mas o serviço recusou-a.', kindName(r.kind));
  return tr('Chave do {0} guardada. Não deu para a testar agora.', kindName(r.kind));
}

export function ApiKeys() {
  const app = useApp();
  const v = useVault();
  const [draft, setDraft] = useState('');
  const [busy, setBusy] = useState<KeyKind | 'new' | null>(null);
  const [phone, setPhone] = useState(false);

  // Volta a testar sozinha as chaves com teste antigo (uma vez por semana).
  useEffect(() => {
    const now = Date.now();
    for (const k of keyKinds) {
      const c = loadVault().checks[k];
      if (getKey(k) && (!c || c.ok === undefined || now - c.at > RECHECK_MS)) void checkKey(k, defaultFetcher);
    }
  }, []);

  const add = async () => {
    if (!draft.trim() || busy) return;
    setBusy('new');
    const r = await placeKey(draft, defaultFetcher);
    setBusy(null);
    if (r.kind) setDraft('');
    app.toast(placedText(r));
  };

  const test = async (k: KeyKind) => {
    setBusy(k);
    const ok = await checkKey(k, defaultFetcher);
    setBusy(null);
    app.toast(ok === true ? tr('{0}: chave válida.', kindName(k)) : ok === false ? tr('{0}: o serviço recusou a chave.', kindName(k)) : tr('{0}: sem resposta, tente mais tarde.', kindName(k)));
  };

  return (
    <div className="py-2">
      <div className="text-[13px] text-muted">
        {tr('Escreva ou cole qualquer chave: a app reconhece de que serviço é, testa-a e guarda-a cifrada nesta TV. No ecrã só aparecem os 4 últimos caracteres.')}
      </div>
      <div className="mt-3 flex items-center">
        <div className="flex-1 mr-3">
          <TextField label={tr('Nova chave')} value={draft} onChange={setDraft} onSubmit={() => void add()} focusKey="key-new" dense reveal />
        </div>
        <Button focusKey="key-new-save" icon="key" variant="filled" label={busy === 'new' ? tr('A testar…') : tr('Guardar')} disabled={!draft.trim() || !!busy} onPress={() => void add()} />
        {loginRelay && (
          <div className="ml-3">
            <Button focusKey="keys-phone" icon="qr_code" variant="tonal" label={tr('Pelo telemóvel')} onPress={() => setPhone(true)} />
          </div>
        )}
      </div>

      {keyKinds.map((k) => {
        const s = statusText(v, k);
        const has = !!v.keys[k];
        return (
          <div key={k} className="flex items-center min-h-[60px] py-2">
            <Icon name="key" size={22} style={{ color: s.tone === 'ok' ? 'var(--c-primary)' : s.tone === 'bad' ? 'var(--c-accent)' : 'var(--c-muted)' }} />
            <div className="ml-4 flex-1 min-w-0">
              <div className="text-[16px]">
                {kindName(k)} <span className="text-[13px] text-muted">· {info[k].use()}</span>
              </div>
              <div className="text-[13px]" style={{ color: s.tone === 'bad' ? 'var(--c-accent)' : 'var(--c-muted)' }}>
                {busy === k ? tr('A testar…') : s.text}
              </div>
            </div>
            {has && (
              <>
                <Button focusKey={`key-test-${k}`} icon="refresh" variant="outlined" label={tr('Testar')} disabled={!!busy} onPress={() => void test(k)} />
                <div className="ml-2">
                  <Button
                    focusKey={`key-del-${k}`}
                    icon="delete"
                    variant="outlined"
                    label={tr('Apagar')}
                    onPress={() => {
                      setKey(k, '');
                      app.toast(tr('Chave do {0} apagada.', kindName(k)));
                    }}
                  />
                </div>
              </>
            )}
          </div>
        );
      })}

      <div className="flex items-center min-h-[60px] py-2">
        <Icon name="auto_awesome" size={22} style={{ color: 'var(--c-muted)' }} />
        <div className="ml-4 flex-1 min-w-0">
          <div className="text-[16px]">{tr('IA preferida')}</div>
          <div className="text-[13px] text-muted">{tr('Com as duas chaves, se uma for recusada usa a outra.')}</div>
        </div>
        <Segmented<AiKind>
          className="w-[240px]"
          focusPrefix="key-ai"
          value={v.ai}
          onChange={(x) => setPreferredAi(x)}
          options={[
            { value: 'gemini', label: 'Gemini' },
            { value: 'groq', label: 'Groq' },
          ]}
        />
      </div>

      {phone && (
        <PhonePanel
          title={tr('Chaves pelo telemóvel')}
          steps={[
            tr('1. Aponte a câmara do telemóvel ao código QR.'),
            tr('2. Cole as chaves no telemóvel (só as que tiver).'),
            tr('3. Carregue em "Enviar para a TV".'),
          ]}
          busyText={tr('Chaves recebidas.')}
          mode="keys"
          parse={parsePhoneKeys}
          onData={async (keys) => {
            setPhone(false);
            const got: Promise<{ kind: KeyKind | null; ok?: boolean }>[] = [];
            if (keys.opensubtitles) got.push(placeKey(keys.opensubtitles, defaultFetcher, 'opensubtitles'));
            if (keys.subdl) got.push(placeKey(keys.subdl, defaultFetcher, 'subdl'));
            if (keys.aiKey) got.push(placeKey(keys.aiKey, defaultFetcher, keys.aiEngine ?? 'gemini'));
            if (keys.aiEngine) setPreferredAi(keys.aiEngine);
            const res = await Promise.all(got);
            const bad = res.filter((r) => r.ok === false).map((r) => (r.kind ? kindName(r.kind) : '?'));
            app.toast(bad.length ? tr('Chaves guardadas. Recusadas: {0}.', bad.join(', ')) : tr('{0} chaves guardadas.', res.length));
            return null;
          }}
          onClose={() => setPhone(false)}
        />
      )}
    </div>
  );
}
