// Definições > Chaves de API: um só sítio para as chaves (cifradas na TV).
// Escreve-se (ou envia-se do telemóvel) e a app reconhece de que serviço é,
// testa-a e mostra só os 4 últimos caracteres.
import { useEffect, useState } from 'react';
import { useApp } from '../app/state';
import {
  checkKey,
  cleanKey,
  detectKind,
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
import { fetchPcKeys, lastPcHost } from '../core/pcKeys';
import { loginRelay } from '../core/phoneLogin';
import { tr } from '../i18n';
import { defaultFetcher } from '../subtitles/online';
import { parseAnyKeys, type PhoneKeys } from '../subtitles/phone';
import { Button, Segmented } from '../ui/Button';
import { ConfirmDialog, type DialogSpec } from '../ui/ConfirmDialog';
import { setFocus } from '../ui/focus';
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

type Placed = { kind: KeyKind | null; ok?: boolean };

/** Janela com o resultado de guardar uma chave. */
export function placedDialog(r: Placed, close: () => void, removeBad: (k: KeyKind) => void): DialogSpec {
  if (!r.kind)
    return {
      icon: 'error_outline',
      tone: 'bad',
      title: tr('Chave não reconhecida'),
      text: tr('Nenhum serviço aceitou esta chave, por isso não foi guardada. Confirme se copiou a chave inteira.'),
      primary: { label: tr('OK'), onPress: close },
    };
  const name = kindName(r.kind);
  const masked = maskKey(getKey(r.kind));
  if (r.ok === true)
    return {
      icon: 'check_circle',
      tone: 'ok',
      title: tr('Chave guardada'),
      text: tr('{0} ({1}) confirmou que a chave é válida. Ficou guardada cifrada nesta TV.', name, masked),
      primary: { label: tr('OK'), icon: 'check', onPress: close },
    };
  if (r.ok === false) {
    const kind = r.kind;
    return {
      icon: 'error_outline',
      tone: 'bad',
      title: tr('O serviço recusou a chave'),
      text: tr('{0} não aceitou a chave {1}. Assim não vai funcionar: confirme se a copiou inteira ou crie outra no site do serviço.', name, masked),
      primary: { label: tr('Apagar esta chave'), icon: 'delete', onPress: () => removeBad(kind) },
      secondary: { label: tr('Manter'), onPress: close },
    };
  }
  return {
    icon: 'key',
    tone: 'info',
    title: tr('Chave guardada sem teste'),
    text: tr('A chave do {0} ({1}) ficou guardada, mas não deu para a testar agora. A app volta a testá-la sozinha.', name, masked),
    primary: { label: tr('OK'), onPress: close },
  };
}

export function ApiKeys() {
  const app = useApp();
  const v = useVault();
  const [draft, setDraft] = useState('');
  const [busy, setBusy] = useState<KeyKind | 'new' | null>(null);
  const [phone, setPhone] = useState(false);
  const [pc, setPc] = useState(false);
  const [pcHost, setPcHost] = useState(lastPcHost);
  const [pcPin, setPcPin] = useState('');
  const [pcNote, setPcNote] = useState('');
  const [dialog, setDialog] = useState<DialogSpec | null>(null);
  const close = () => {
    setDialog(null);
    setFocus('key-new');
  };
  const removeBad = (k: KeyKind) => {
    setKey(k, '');
    close();
    app.toast(tr('Chave do {0} apagada.', kindName(k)));
  };

  // Volta a testar sozinha as chaves com teste antigo (uma vez por semana).
  useEffect(() => {
    const now = Date.now();
    for (const k of keyKinds) {
      const c = loadVault().checks[k];
      if (getKey(k) && (!c || c.ok === undefined || now - c.at > RECHECK_MS)) void checkKey(k, defaultFetcher);
    }
  }, []);

  const store = async (raw: string) => {
    setDialog(null);
    setBusy('new');
    const r = await placeKey(raw, defaultFetcher);
    setBusy(null);
    if (r.kind) setDraft('');
    setDialog(placedDialog(r, close, removeBad));
  };

  const add = () => {
    const raw = cleanKey(draft);
    if (!raw || busy) return;
    // Já há uma chave diferente para o mesmo serviço: pergunta antes de a trocar.
    const kind = detectKind(raw);
    const old = kind ? getKey(kind) : '';
    if (kind && old && old !== raw) {
      setDialog({
        icon: 'swap_horiz',
        tone: 'info',
        title: tr('Substituir a chave do {0}?', kindName(kind)),
        text: tr('Já tem uma chave guardada ({0}). A nova ({1}) fica no lugar dela.', maskKey(old), maskKey(raw)),
        primary: { label: tr('Substituir'), icon: 'swap_horiz', onPress: () => void store(raw) },
        secondary: { label: tr('Cancelar'), onPress: close },
      });
      return;
    }
    void store(raw);
  };

  const askDelete = (k: KeyKind) =>
    setDialog({
      icon: 'delete',
      tone: 'bad',
      title: tr('Apagar a chave do {0}?', kindName(k)),
      text: tr('Esta chave serve para: {0}. Deixa de funcionar até guardar outra.', info[k].use()),
      primary: { label: tr('Apagar'), icon: 'delete', onPress: () => removeBad(k) },
      secondary: { label: tr('Cancelar'), onPress: close },
      focusSecondary: true,
    });

  const test = async (k: KeyKind) => {
    setBusy(k);
    const ok = await checkKey(k, defaultFetcher);
    setBusy(null);
    app.toast(ok === true ? tr('{0}: chave válida.', kindName(k)) : ok === false ? tr('{0}: o serviço recusou a chave.', kindName(k)) : tr('{0}: sem resposta, tente mais tarde.', kindName(k)));
  };

  async function received(keys: PhoneKeys, title: string): Promise<void> {
      const got: Promise<{ kind: KeyKind | null; ok?: boolean }>[] = [];
      for (const [kind, v] of Object.entries(keys.vault ?? {})) if (v) got.push(placeKey(v, defaultFetcher, kind as KeyKind));
      if (keys.opensubtitles) got.push(placeKey(keys.opensubtitles, defaultFetcher, 'opensubtitles'));
      if (keys.subdl) got.push(placeKey(keys.subdl, defaultFetcher, 'subdl'));
      if (keys.aiKey) got.push(placeKey(keys.aiKey, defaultFetcher, keys.aiEngine ?? 'gemini'));
      if (keys.aiEngine) setPreferredAi(keys.aiEngine);
      const res = await Promise.all(got);
      setDialog({
        icon: res.some((r) => r.ok === false || !r.kind) ? 'error_outline' : 'check_circle',
        tone: res.some((r) => r.ok === false || !r.kind) ? 'bad' : 'ok',
        title: res.length ? title.replace('{0}', String(res.length)) : tr('Nenhuma chave recebida'),
        lines: res.map((r) =>
          !r.kind
            ? { text: tr('Uma chave não foi reconhecida e não ficou guardada.'), tone: 'bad' as const }
            : r.ok === true
              ? { text: tr('{0}: guardada e válida.', kindName(r.kind)), tone: 'ok' as const }
              : r.ok === false
                ? { text: tr('{0}: guardada, mas o serviço recusou-a.', kindName(r.kind)), tone: 'bad' as const }
                : { text: tr('{0}: guardada, por testar.', kindName(r.kind)) },
        ),
        primary: { label: tr('OK'), icon: 'check', onPress: close },
      });
  }

  async function fromPc(): Promise<void> {
    setPcNote(tr('A ligar ao PC…'));
    const r = await fetchPcKeys(pcHost, pcPin);
    if (r === 'address') return setPcNote(tr('Escreva o endereço que o PC mostra, por exemplo 192.168.2.250.'));
    if (r === 'pin') return setPcNote(tr('O PC recusou o código. Confirme os 6 dígitos.'));
    if (r === 'offline') return setPcNote(tr('O PC não respondeu. No PC, abra Definições > Chaves de API > Enviar para a TV e confirme que estão na mesma rede.'));
    if (r === 'empty') return setPcNote(tr('O PC não tem chaves que a TV use.'));
    setPc(false);
    setPcPin('');
    setPcNote('');
    await received(r, tr('{0} chaves recebidas do PC'));
  }

  return (
    <div className="py-2">
      <div className="text-[13px] text-muted">
        {tr('Escreva ou cole qualquer chave: a app reconhece de que serviço é, testa-a e guarda-a cifrada nesta TV. No ecrã só aparecem os 4 últimos caracteres.')}
      </div>
      <div className="mt-3 flex items-center">
        <div className="flex-1 mr-3">
          <TextField label={tr('Nova chave')} value={draft} onChange={setDraft} onSubmit={add} focusKey="key-new" dense reveal />
        </div>
        <Button focusKey="key-new-save" icon="key" variant="filled" label={busy === 'new' ? tr('A testar…') : tr('Guardar')} disabled={!draft.trim() || !!busy} onPress={add} />
        {loginRelay && (
          <div className="ml-3">
            <Button focusKey="keys-phone" icon="qr_code" variant="tonal" label={tr('Pelo telemóvel')} onPress={() => setPhone(true)} />
          </div>
        )}
        <div className="ml-3">
          <Button focusKey="keys-pc" icon="link" variant="tonal" label={tr('Do PC')} onPress={() => setPc(!pc)} />
        </div>
      </div>
      {pc && (
        <div className="mt-3">
          <div className="text-[13px] text-muted">{tr('No PC: Definições > Chaves de API > Enviar para a TV. Escreva aqui o endereço e o código que o PC mostra.')}</div>
          <div className="mt-2 flex items-center">
            <div className="flex-1 mr-3">
              <TextField label={tr('Endereço do PC')} value={pcHost} onChange={setPcHost} focusKey="keys-pc-host" dense />
            </div>
            <div className="w-[200px] mr-3">
              <TextField label={tr('Código')} value={pcPin} onChange={setPcPin} onSubmit={() => void fromPc()} focusKey="keys-pc-pin" maxLength={6} dense />
            </div>
            <Button focusKey="keys-pc-go" icon="check" variant="filled" label={tr("Receber")} disabled={!pcHost.trim() || pcPin.trim().length < 6} onPress={() => void fromPc()} />
          </div>
          {pcNote && <div className="mt-2 text-[13px] text-muted">{pcNote}</div>}
        </div>
      )}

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
                    onPress={() => askDelete(k)}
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

      {dialog && <ConfirmDialog spec={dialog} onClose={close} />}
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
          parse={parseAnyKeys}
          onData={async (keys) => {
            setPhone(false);
            await received(keys, tr('{0} chaves recebidas do telemóvel', '{0}'));
            return null;
          }}
          onClose={() => setPhone(false)}
        />
      )}
    </div>
  );
}
