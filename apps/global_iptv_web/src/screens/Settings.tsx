import { useEffect, useRef, useState, type ReactNode, type RefObject } from 'react';
import { useApp, useLibraryVersion, useProgressVersion } from '../app/state';
import type { QualityMode } from '../core/quality';
import type { Latency, NightMode } from '../core/storage';
import { clearErrors, readErrors } from '../core/errorLog';
import type { Engine } from '../core/storage';
import type { LiveFormat } from '../core/xtream';
import { avplayAvailable } from '../player/avplay';
import { deviceLabel } from '../platform/platform';
import { video } from '../player';
import { AppBar } from '../ui/AppBar';
import { Button, Segmented } from '../ui/Button';
import { FocusContext, setFocus, useInitialFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import type { IconName } from '../ui/icons';
import { PinDialog } from '../ui/PinDialog';
import { lang, languages, setLang, tr, type Lang } from '../i18n';
import { lastUpdateCheck, useUpdater } from '../core/appUpdate';
import { loadSubtitleSettings, saveSubtitleSettings } from '../subtitles/online';
import { TextField } from '../ui/TextField';
import { loginRelay } from '../core/phoneLogin';
import { parsePhoneKeys } from '../subtitles/phone';
import { PhonePanel, Qr } from './PhoneLoginPanel';
import { buildDiagnostic } from '../core/diagnostic';
import { setVideoDebug, videoDebug } from '../core/videoDebug';
import { loadRemoteLog, remoteLogStats, setRemoteLog } from '../core/remoteLog';
import { releases } from '../core/changelog';
import { UpdateDialog } from '../ui/UpdateDialog';
import { restartApp } from '../core/restartApp';
import { contentLanguages, loadContentSettings, saveContentSettings } from '../core/contentLang';
import { loadVodCountries, saveVodCountries, VOD_COUNTRY_CHOICES } from '../core/vodCountries';
import { countryByCode } from '../core/categories';
import { MAX_SUB_LANGS, SUB_LANGS, subLangName, toggleSubLang } from '../subtitles/prefs';
import { SideNavItem } from '../ui/CategorySidebar';
import { currentGuide, loadGuide, onGuideChange, savedXmltvUrl, SERVER_GUIDE, setXmltvUrl, xmltvUrlFor } from '../core/xmltvSource';
import { XtreamError } from '../core/xtream';

// Definições (como o ecrã de Definições da app Android TV, só com o que
// faz sentido na Samsung).

function Section({ title, icon = 'settings', children }: { title: string; icon?: IconName; children: ReactNode }) {
  return (
    <div className="pt-6" data-section={title} data-icon={icon}>
      <div className="mb-2 text-[15px] font-semibold text-muted">{title}</div>
      <div className="rounded-[14px] bg-surface px-5 py-2" style={{ border: '1px solid var(--c-white-13)' }}>
        {children}
      </div>
    </div>
  );
}

function versionLabel(up: ReturnType<typeof useUpdater>): string {
  if (!up) return tr('Versão {0}', __APP_VERSION__);
  const r = up.running;
  const v = `${tr('Versão {0}', r.version)} (${r.commit})`;
  return r.source === 'update' ? `${v} · ${tr('atualizada pela internet')}` : v;
}

function updateText(up: NonNullable<ReturnType<typeof useUpdater>>): string {
  switch (up.status) {
    case 'checking':
      return tr('A procurar…');
    case 'downloading':
      return tr('A descarregar a versão nova…');
    case 'ready':
      return tr('Versão {0} pronta. Entra na próxima vez que abrir a app.', up.pending ? `${up.pending.version} (${up.pending.commit})` : '');
    case 'latest':
      return tr('Tem a versão mais recente.');
    case 'error':
      return tr('Não foi possível procurar agora. Tente de novo mais tarde.');
    case 'reinstall':
      return tr('Há uma versão que tem de ser instalada pelo PC.');
    case 'disabled':
      return tr('Desligadas neste pacote.');
    default:
      return tr('Automáticas: a app procura sozinha versões novas.');
  }
}

function withTime(text: string): string {
  const t = lastUpdateCheck();
  if (!t) return text;
  const hh = String(t.getHours()).padStart(2, '0');
  const mm = String(t.getMinutes()).padStart(2, '0');
  return `${text} ${tr('Última procura às {0}.', `${hh}:${mm}`)}`;
}

/** Línguas preferidas das legendas (até 3, pela ordem em que se escolhem). */
function SubtitlePrefs() {
  const [s, setS] = useState(loadSubtitleSettings);
  const set = (patch: Partial<typeof s>) => {
    const next = { ...loadSubtitleSettings(), ...patch };
    setS(next);
    saveSubtitleSettings(next);
  };
  const full = s.langs.length >= MAX_SUB_LANGS;
  return (
    <>
      <Row icon="subtitles" title={tr('Ligar legendas sozinho')} subtitle={tr('Ao abrir um vídeo, liga a legenda na 1.ª língua preferida que existir.')}>
        <Segmented<number>
          className="w-[200px]"
          focusPrefix="subauto"
          value={s.auto ? 1 : 0}
          onChange={(v) => set({ auto: v === 1 })}
          options={[
            { value: 1, label: tr('Sim') },
            { value: 0, label: tr('Não') },
          ]}
        />
      </Row>
      <div className="py-2">
        <div className="text-[15px]">{tr('Línguas preferidas')}</div>
        <div className="text-[13px] text-muted">
          {s.langs.length
            ? tr('Por ordem: {0}. Também ordenam as legendas online.', s.langs.map((c, i) => `${i + 1}. ${subLangName(c)}`).join(', '))
            : tr('Nenhuma escolhida. Escolha até 3, pela ordem que prefere.')}
        </div>
        <div className="mt-3 flex flex-wrap">
          {SUB_LANGS.map((l) => {
            const pos = s.langs.indexOf(l.code);
            return (
              <div key={l.code} className="mr-2 mb-2">
                <Button
                  focusKey={`sublang-${l.code}`}
                  variant={pos >= 0 ? 'filled' : 'outlined'}
                  label={pos >= 0 ? `${pos + 1} · ${subLangName(l.code)}` : subLangName(l.code)}
                  disabled={pos < 0 && full}
                  onPress={() => set({ langs: toggleSubLang(s.langs, l.code) })}
                />
              </div>
            );
          })}
        </div>
        {full && <div className="text-[12px] text-muted">{tr('Já tem 3. Tire uma para escolher outra.')}</div>}
      </div>
    </>
  );
}

/** Chaves grátis do OpenSubtitles e do SubDL (ficam só nesta TV). */
function SubtitleKeys() {
  const [s, setS] = useState(loadSubtitleSettings);
  const [phone, setPhone] = useState(false);
  const set = (patch: Partial<typeof s>) => {
    const next = { ...loadSubtitleSettings(), ...patch };
    setS(next);
    saveSubtitleSettings(next);
  };
  return (
    <div className="py-2">
      <div className="text-[13px] text-muted">
        {tr('Para procurar legendas no leitor (Opções > Legendas). Chaves grátis: opensubtitles.com > API consumers; subdl.com > painel > API.')}
      </div>
      <div className="mt-3 flex">
        <div className="flex-1 mr-3">
          <TextField label={tr('Chave OpenSubtitles')} value={s.opensubtitles} onChange={(v) => set({ opensubtitles: v.trim() })} focusKey="key-os" dense />
        </div>
        <div className="flex-1">
          <TextField label={tr('Chave SubDL')} value={s.subdl} onChange={(v) => set({ subdl: v.trim() })} focusKey="key-subdl" dense />
        </div>
      </div>
      <div className="mt-4 text-[13px] text-muted">
        {tr('Tradução por IA: chave grátis em aistudio.google.com (Gemini) ou console.groq.com (Groq).')}
      </div>
      <div className="mt-3 flex items-center">
        <Segmented<'gemini' | 'groq'>
          className="w-[240px] mr-3"
          value={s.aiEngine}
          onChange={(v) => set({ aiEngine: v })}
          options={[
            { value: 'gemini', label: 'Gemini' },
            { value: 'groq', label: 'Groq' },
          ]}
        />
        <div className="flex-1">
          <TextField label={tr('Chave da IA')} value={s.aiKey} onChange={(v) => set({ aiKey: v.trim() })} focusKey="key-ai" dense />
        </div>
      </div>
      {loginRelay && (
        <div className="mt-3">
          <Button focusKey="keys-phone" icon="qr_code" variant="tonal" label={tr('Escrever as chaves no telemóvel')} onPress={() => setPhone(true)} />
        </div>
      )}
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
            set(keys);
            setPhone(false);
            return null;
          }}
          onClose={() => setPhone(false)}
        />
      )}
    </div>
  );
}

/** Países preferidos em Filmes e Séries (por perfil). */
function VodCountryPrefs() {
  const app = useApp();
  const [v, setV] = useState(() => loadVodCountries(app.profile.id));
  const set = (next: typeof v) => {
    setV(next);
    saveVodCountries(app.profile.id, next);
  };
  const names = v.codes.map((c) => countryByCode(c)?.name ?? c).join(', ');
  return (
    <div className="py-2">
      <div className="flex items-center">
        <Icon name="public" size={24} style={{ color: 'var(--c-muted)' }} />
        <div className="ml-4 flex-1 min-w-0">
          <div className="text-[16px]">{tr('Filmes e séries: países e línguas')}</div>
          <div className="text-[13px] text-muted">
            {v.codes.length ? (v.limit ? names : tr('{0} (só destaques)', names)) : tr('Automático: todo o catálogo.')}
          </div>
        </div>
        <Segmented<number>
          className="w-[300px]"
          focusPrefix="vodc"
          value={v.limit ? 1 : 0}
          onChange={(x) => set({ ...v, limit: x === 1 })}
          options={[
            { value: 1, label: tr('Tudo') },
            { value: 0, label: tr('Só destaques') },
          ]}
        />
      </div>
      <div className="mt-3 ml-10 flex flex-wrap">
        {VOD_COUNTRY_CHOICES.map((c) => {
          const on = v.codes.includes(c);
          return (
            <div key={c} className="mr-2 mb-2">
              <Button
                focusKey={`vodc-${c}`}
                variant={on ? 'filled' : 'outlined'}
                label={countryByCode(c)?.name ?? c}
                onPress={() => set({ ...v, codes: on ? v.codes.filter((x) => x !== c) : [...v.codes, c] })}
              />
            </div>
          );
        })}
      </div>
    </div>
  );
}

/** Língua dos títulos e descrições de filmes e séries (TMDB ou IA). */
function ContentLangPrefs() {
  const [c, setC] = useState(loadContentSettings);
  const ai = loadSubtitleSettings().aiKey.trim();
  const set = (patch: Partial<typeof c>) => {
    const next = { ...c, ...patch };
    setC(next);
    saveContentSettings(next);
  };
  return (
    <div className="py-2">
      <div className="flex items-center">
        <Icon name="translate" size={24} style={{ color: 'var(--c-muted)' }} />
        <div className="ml-4 flex-1 min-w-0">
          <div className="text-[16px]">{tr('Títulos e descrições')}</div>
          <div className="text-[13px] text-muted">
            {c.tmdbKey.trim()
              ? tr('Título, descrição e géneros oficiais do TMDB nesta língua.')
              : ai
                ? tr('A descrição é traduzida pela IA das legendas. Com a chave TMDB também os títulos e géneros.')
                : tr('Precisa da chave TMDB (abaixo) ou de uma chave de IA (em Legendas online).')}
          </div>
        </div>
      </div>
      <div className="mt-3 ml-10 flex flex-wrap">
        {contentLanguages.map((l) => (
          <div key={l.code || 'orig'} className="mr-2 mb-2">
            <Button
              focusKey={`clang-${l.code || 'orig'}`}
              variant={c.lang === l.code ? 'filled' : 'outlined'}
              label={lang() === 'en' ? l.en : l.pt}
              onPress={() => set({ lang: l.code })}
            />
          </div>
        ))}
      </div>
      <div className="mt-2 ml-10">
        <TextField label={tr('Chave da API do TMDB (v3)')} value={c.tmdbKey} onChange={(v) => set({ tmdbKey: v.trim() })} focusKey="key-tmdb" dense />
        <div className="mt-1 text-[12px] text-muted">{tr('Grátis em themoviedb.org > Definições > API.')}</div>
      </div>
    </div>
  );
}

/** Novidades das últimas versões (CHANGELOG.md). */
function NewsRow() {
  const [open, setOpen] = useState(false);
  return (
    <>
      <Row icon="system_update" title={tr('Novidades')} subtitle={tr('O que mudou nas últimas versões.')}>
        <Button focusKey="news-open" variant="outlined" label={tr('Ver')} onPress={() => setOpen(true)} />
      </Row>
      {open && (
        <UpdateDialog
          title={tr('Novidades')}
          text={tr('Versão {0}', __APP_VERSION__)}
          releases={releases.slice(0, 5)}
          primary={{ label: tr('Fechar'), onPress: () => setOpen(false) }}
          onClose={() => {
            setOpen(false);
            setTimeout(() => setFocus('news-open'), 0);
          }}
        />
      )}
    </>
  );
}

/** Diagnóstico do vídeo: faixas meio transparentes e medidas no ecrã. */
function VideoDebugRow() {
  const [on, setOn] = useState(videoDebug);
  return (
    <Row icon="bug_report" title={tr('Diagnóstico do vídeo')} subtitle={tr('Mostra as medidas do vídeo e deixa ver por trás das margens. Só para suporte.')}>
      <Segmented<string>
        className="w-[220px]"
        value={on ? 'on' : 'off'}
        onChange={(v) => {
          setVideoDebug(v === 'on');
          setOn(v === 'on');
        }}
        options={[
          { value: 'off', label: tr('Desligado') },
          { value: 'on', label: tr('Ligado') },
        ]}
      />
    </Row>
  );
}

/** Envia erros, tempo das teclas e memória para um recetor no PC (só rede de casa). */
function RemoteLogRow() {
  const [saved, setSaved] = useState(loadRemoteLog);
  const [host, setHost] = useState(() => loadRemoteLog()?.host ?? localStorage.getItem('giptv.remoteLog.last') ?? '');
  const [, tick] = useState(0);
  useEffect(() => {
    if (!saved) return;
    const t = setInterval(() => tick((n) => n + 1), 2000);
    return () => clearInterval(t);
  }, [saved]);
  const st = remoteLogStats();
  const mins = saved ? Math.max(0, Math.ceil((saved.until - Date.now()) / 60000)) : 0;
  return (
    <Row
      icon="bug_report"
      title={tr('Enviar registo para o PC')}
      subtitle={
        saved
          ? tr('Ligado para {0}: {1} enviados, {2} falhas. Desliga-se em {3} min.', saved.host, st.sent, st.failed, mins)
          : tr('Para o suporte: envia erros, tempo das teclas e memória para um PC da rede de casa. Sem endereços nem palavras-passe. Desliga-se ao fim de 2 horas, mesmo que feche a app.')
      }
    >
      <div className="w-[230px]">
        <TextField label={tr('IP do PC')} value={host} onChange={(v) => setHost(v.trim())} focusKey="remote-log-host" dense />
      </div>
      <div className="w-2" />
      <Button
        variant="outlined"
        label={saved ? tr('Desligar') : tr('Ligar')}
        disabled={!saved && !host}
        onPress={() => {
          if (saved) return setSaved(setRemoteLog(''));
          localStorage.setItem('giptv.remoteLog.last', host);
          setSaved(setRemoteLog(host));
        }}
      />
    </Row>
  );
}

/** Registo de erros (só nesta TV), para mostrar ao suporte. */
function ErrorLogRow() {
  const app = useApp();
  const [open, setOpen] = useState(false);
  const [qr, setQr] = useState(false);
  const up = useUpdater();
  const [list, setList] = useState(readErrors);
  const fmt = (t: number) => {
    const d = new Date(t);
    const p = (n: number) => String(n).padStart(2, '0');
    return `${p(d.getDate())}/${p(d.getMonth() + 1)} ${p(d.getHours())}:${p(d.getMinutes())}`;
  };
  return (
    <>
      <Row icon="bug_report" title={tr('Registo de erros')} subtitle={list.length ? tr('{0} erros guardados nesta TV. Sem endereços nem palavras-passe.', list.length) : tr('Sem erros registados.')}>
        <Button variant="outlined" label={open ? tr('Esconder') : tr('Ver')} disabled={!list.length} onPress={() => setOpen(!open)} />
        <div className="w-2" />
        <Button variant="outlined" label={qr ? tr('Esconder QR') : tr('Enviar ao suporte')} onPress={() => setQr(!qr)} />
        <div className="w-2" />
        <Button
          variant="outlined"
          label={tr('Apagar')}
          disabled={!list.length}
          onPress={() => {
            clearErrors();
            setList([]);
            setOpen(false);
          }}
        />
      </Row>
      {qr && (
        <div className="mb-3 flex items-center rounded-xl p-4" style={{ background: 'var(--c-black-25)' }}>
          <div className="flex-none rounded-lg p-3" style={{ background: '#ffffff' }}>
            <Qr
              level="L"
              size={260}
              text={buildDiagnostic({
                version: __APP_VERSION__,
                commit: up ? `${up.running.commit}${up.running.source === 'update' ? ' net' : ''}` : 'dev',
                device: deviceLabel(),
                engine: video.state.engine || app.settings.engine,
                format: app.settings.format,
                quality: app.settings.quality,
                latency: app.settings.latency,
                lang: lang(),
                errors: list,
              })}
            />
          </div>
          <div className="ml-6 text-[15px] leading-relaxed">
            <div className="text-[18px] font-bold">{tr('Diagnóstico para o suporte')}</div>
            <div className="mt-2 text-muted">{tr('1. Aponte a câmara do telemóvel ao código.')}</div>
            <div className="text-muted">{tr('2. Copie o texto que aparece e envie ao suporte (WhatsApp ou e-mail).')}</div>
            <div className="mt-2 text-faint">{tr('Leva a versão da app, o modelo da TV e os últimos erros. Não leva o servidor, o utilizador nem a palavra-passe.')}</div>
          </div>
        </div>
      )}
      {open && (
        <div className="mb-3 rounded-xl px-4 py-2 text-[13px]" style={{ background: 'var(--c-black-25)' }}>
          {list.slice(0, 30).map((e, i) => (
            <div key={i} className="py-1 flex">
              <span className="flex-none w-[110px] text-muted">{fmt(e.t)}</span>
              <span className="flex-none w-[220px] ellipsis text-muted">{e.where}</span>
              <span className="ml-2 min-w-0 flex-1">{e.msg}</span>
            </div>
          ))}
        </div>
      )}
    </>
  );
}

/** Atualização automática (só no pacote da TV). */
function UpdateRow() {
  const up = useUpdater()!;
  const busy = up.status === 'checking' || up.status === 'downloading';
  const [channel, setChannel] = useState(up.channel);
  return (
    <>
    {up.setChannel && channel && (
      <Row
        icon="system_update"
        title={tr('Canal de atualizações')}
        subtitle={tr('Estável recebe só as versões aprovadas pelo operador. Beta recebe todas, para testes.')}
      >
        <Segmented<string>
          className="w-[260px]"
          value={channel}
          onChange={(v) => {
            const c = v === 'beta' ? 'beta' : 'stable';
            up.setChannel?.(c);
            setChannel(c);
          }}
          options={[
            { value: 'stable', label: tr('Estável') },
            { value: 'beta', label: tr('Beta') },
          ]}
        />
      </Row>
    )}
    <Row icon="system_update" title={tr('Atualizações')} subtitle={withTime(updateText(up))}>
      {up.status === 'ready' ? (
        <Button focusKey="update-restart" label={tr('Abrir já a versão nova')} onPress={() => restartApp()} />
      ) : (
        <Button
          focusKey="update-check"
          variant="outlined"
          label={tr('Procurar agora')}
          disabled={busy || up.status === 'disabled'}
          onPress={() => void up.check()}
        />
      )}
    </Row>
    </>
  );
}

/** Guia de TV externo (XMLTV): endereço, estado e atualizar. */
function GuideSection() {
  const app = useApp();
  const client = app.client!;
  const [saved, setSaved] = useState(() => savedXmltvUrl(client.accountKey));
  const usingServer = saved === SERVER_GUIDE;
  const [url, setUrl] = useState(() => (usingServer ? '' : saved));
  const [active, setActive] = useState('');
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState('');
  const [, bump] = useState(0);
  useEffect(() => onGuideChange(() => bump((x) => x + 1)), []);
  useEffect(() => {
    void xmltvUrlFor(client).then(setActive);
  }, [saved]);
  const guide = currentGuide(client);
  const serverUrl = client.serverXmltvUrl();

  async function refresh(next = url.trim() ? url : usingServer ? SERVER_GUIDE : '') {
    setXmltvUrl(client.accountKey, next);
    setSaved(next);
    setUrl(next === SERVER_GUIDE ? '' : next);
    setMsg('');
    setBusy(true);
    try {
      const g = await loadGuide(client, true);
      setMsg(g ? tr('Guia carregado: {0} canais.', g.channels) : tr('Sem guia externo. A app usa o guia do servidor.'));
    } catch (e) {
      setMsg(e instanceof XtreamError ? e.message : tr('Não foi possível ler o guia.'));
    } finally {
      setBusy(false);
    }
  }

  const at = guide ? new Date(guide.data.at) : null;
  const status = busy
    ? tr('A descarregar e a ler o guia… pode demorar um minuto.')
    : msg ||
      (guide && at
        ? tr('{0} canais com guia, atualizado às {1}.', guide.channels, `${String(at.getHours()).padStart(2, '0')}:${String(at.getMinutes()).padStart(2, '0')}`)
        : active
          ? tr('Ainda não carregado.')
          : tr('Sem guia externo. A app usa o guia do servidor.'));

  return (
    <Section icon="calendar_today" title={tr('Guia de TV (XMLTV)')}>
      <div className="py-2">
        <div className="text-[15px]">{tr('Endereço do guia')}</div>
        <div className="text-[13px] text-muted">
          {tr('Um guia XMLTV (.xml ou .xml.gz) substitui o guia do servidor e permite procurar programas na Pesquisa.')}
          {app.account?.m3u && !saved && active ? ' ' + tr('A sua lista já indica um guia.') : ''}
          {usingServer ? ' ' + tr('A usar o guia completo do servidor.') : ''}
        </div>
        <div className="mt-3">
          <TextField label={tr('Endereço XMLTV')} type="url" value={url} onChange={setUrl} onSubmit={() => void refresh()} />
        </div>
        <div className="mt-3 flex flex-wrap">
          <Button icon="refresh" label={busy ? tr('A carregar…') : tr('Guardar e atualizar')} disabled={busy} onPress={() => void refresh()} />
          {serverUrl && !usingServer && (
            <>
              <div className="w-3" />
              <Button variant="outlined" icon="calendar_today" label={tr('Usar o guia completo do servidor')} disabled={busy} onPress={() => void refresh(SERVER_GUIDE)} />
            </>
          )}
          {saved && (
            <>
              <div className="w-3" />
              <Button variant="outlined" icon="close" label={tr('Tirar')} disabled={busy} onPress={() => void refresh('')} />
            </>
          )}
        </div>
        <div className="mt-3 text-[13px] text-muted">{status}</div>
      </div>
    </Section>
  );
}

function Row({ icon, title, subtitle, children }: { icon: IconName; title: string; subtitle?: string; children?: ReactNode }) {
  return (
    <div className="flex items-center min-h-[64px] py-2">
      <Icon name={icon} size={24} style={{ color: 'var(--c-muted)' }} />
      <div className="ml-4 flex-1 min-w-0">
        <div className="text-[16px]">{title}</div>
        {subtitle && <div className="text-[13px] text-muted">{subtitle}</div>}
      </div>
      {children && <div className="ml-4 flex-none flex items-center">{children}</div>}
    </div>
  );
}

type PinStep = { kind: 'verify'; then: 'change' | 'remove' } | { kind: 'new' } | { kind: 'confirm'; first: string };

/** PIN parental: definir (2x para confirmar), mudar e remover (pede o atual). */
function ParentalSection() {
  const app = useApp();
  const p = app.parental;
  const [, setTick] = useState(0);
  useEffect(() => p.subscribe(() => setTick((x) => x + 1)), [p]);
  const [step, setStep] = useState<PinStep | null>(null);
  const seq = useRef(0);
  const back = (key: string) => {
    setStep(null);
    setTimeout(() => setFocus(key), 0);
  };
  const go = (next: PinStep) => {
    seq.current += 1;
    setStep(next);
  };

  const dialog = (() => {
    if (!step) return null;
    if (step.kind === 'verify')
      return {
        title: tr('PIN atual'),
        text: step.then === 'remove' ? tr('Introduza o PIN para o remover.') : tr('Introduza o PIN atual para o mudar.'),
        submit: (pin: string) => {
          if (!p.check(pin)) return false;
          if (step.then === 'remove') {
            p.removePin();
            app.toast(tr('PIN removido. Os grupos adultos ficam à vista.'));
            back('pin-set');
          } else go({ kind: 'new' });
          return true;
        },
      };
    if (step.kind === 'new')
      return {
        title: tr('Novo PIN'),
        text: tr('Escolha 4 algarismos.'),
        submit: (pin: string) => {
          go({ kind: 'confirm', first: pin });
          return true;
        },
      };
    return {
      title: tr('Confirmar PIN'),
      text: tr('Introduza o mesmo PIN outra vez.'),
      submit: (pin: string) => {
        if (pin !== step.first) return false;
        p.setPin(pin);
        app.toast(tr('PIN guardado. Os grupos adultos ficam bloqueados.'));
        back('pin-change');
        return true;
      },
    };
  })();

  return (
    <Section icon="lock" title={tr('Controlo parental')}>
      <Row
        icon="lock"
        title={tr('PIN de 4 algarismos')}
        subtitle={p.hasPin ? tr('Ativo: grupos adultos e bloqueados ficam escondidos até introduzir o PIN.') : tr('Sem PIN: todos os grupos estão à vista.')}
      >
        {p.hasPin ? (
          <div className="flex">
            <Button focusKey="pin-change" variant="outlined" label={tr('Mudar')} onPress={() => go({ kind: 'verify', then: 'change' })} />
            <div className="w-2" />
            <Button variant="outlined" label={tr('Remover')} onPress={() => go({ kind: 'verify', then: 'remove' })} />
          </div>
        ) : (
          <Button focusKey="pin-set" icon="lock" label={tr('Definir PIN')} onPress={() => go({ kind: 'new' })} />
        )}
      </Row>
      {p.hasPin && p.sessionUnlocked && (
        <Row icon="lock_open" title={tr('Grupos desbloqueados')} subtitle={tr('Ficam à vista até fechar a app.')}>
          <Button
            variant="outlined"
            label={tr('Bloquear agora')}
            onPress={() => {
              p.lockAgain();
              app.toast(tr('Grupos bloqueados de novo.'));
              setTimeout(() => setFocus('pin-change'), 0);
            }}
          />
        </Row>
      )}
      {dialog && (
        <PinDialog key={seq.current} title={dialog.title} text={dialog.text} onSubmit={dialog.submit} onClose={() => back(p.hasPin ? 'pin-change' : 'pin-set')} />
      )}
    </Section>
  );
}


/**
 * Índice das secções à esquerda: com tantas opções, ir direto a "Legendas"
 * ou "Sobre" poupa dezenas de cliques no comando. Segue a secção à vista.
 */
function SettingsIndex({ scroller }: { scroller: RefObject<HTMLDivElement> }) {
  const [sections, setSections] = useState<{ title: string; icon: IconName }[]>([]);
  const [current, setCurrent] = useState(0);
  useEffect(() => {
    const el = scroller.current;
    if (!el) return;
    const read = () => Array.prototype.slice.call(el.querySelectorAll('[data-section]')) as HTMLElement[];
    setSections(read().map((n) => ({ title: n.dataset.section ?? '', icon: (n.dataset.icon ?? 'settings') as IconName })));
    const onScroll = () => {
      const top = el.scrollTop + 40;
      let at = 0;
      read().forEach((n, i) => {
        if (n.offsetTop - el.offsetTop <= top) at = i;
      });
      if (el.scrollTop + el.clientHeight >= el.scrollHeight - 4) at = read().length - 1;
      setCurrent(at);
    };
    onScroll();
    el.addEventListener('scroll', onScroll);
    return () => el.removeEventListener('scroll', onScroll);
  }, []);
  const go = (i: number) => {
    const el = scroller.current;
    const n = el?.querySelectorAll('[data-section]')[i] as HTMLElement | undefined;
    if (el && n) el.scrollTop = n.offsetTop - el.offsetTop - 8;
  };
  return (
    <div className="w-[260px] flex-none pl-6 pr-3 pt-6 overflow-y-auto" style={{ borderRight: '1px solid var(--c-white-08)' }}>
      {sections.map((sct, i) => (
        <SideNavItem key={sct.title} focusKey={`set-idx-${i}`} icon={sct.icon} label={sct.title} selected={i === current} onPress={() => go(i)} />
      ))}
    </div>
  );
}

export function SettingsScreen() {
  const up = useUpdater();
  const app = useApp();
  useLibraryVersion();
  useProgressVersion();
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });
  useInitialFocus(app.account ? 'fmt-ts' : 'set-login');
  const s = app.settings;
  let host = '';
  try {
    host = app.account ? new URL(app.account.server).host : '';
  } catch {
    host = '';
  }
  const recents = app.library?.recents.length ?? 0;
  const halfway = app.progress?.entries.length ?? 0;
  const scroller = useRef<HTMLDivElement>(null);

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="w-full h-full flex flex-col">
        <AppBar title={tr('Definições')} onBack={app.back} />
        <div className="flex-1 flex min-h-0">
          <SettingsIndex scroller={scroller} />
        <div ref={scroller} className="flex-1 overflow-y-auto">
          <div className="w-[760px] ml-10 pb-10">
            <Section icon="person" title={tr('Conta')}>
              {app.account ? (
                <Row icon="person" title={app.account.name || app.account.username} subtitle={app.account.m3u ? tr('Lista M3U em {0}', host) : `${app.account.username}, ${host}`}>
                  <Button variant="outlined" icon="logout" label={tr('Terminar sessão')} onPress={app.logout} />
                </Row>
              ) : (
                <Row icon="person" title={tr('Sem conta ligada')}>
                  <Button focusKey="set-login" icon="link" label={tr('Ligar Xtream')} onPress={() => app.push({ name: 'login' })} />
                </Row>
              )}
              <Row icon="manage_accounts" title={tr('Contas Xtream')} subtitle={tr('Trocar, adicionar ou remover contas')}>
                <Button variant="outlined" label={tr('Gerir contas')} onPress={() => app.push({ name: 'accounts' })} />
              </Row>
              {app.client && (
                <Row icon="speed" title={tr('Testar a fonte')} subtitle={tr('Mede conta, catálogos e arranque do vídeo')}>
                  <Button variant="outlined" label={tr('Testar')} onPress={() => app.push({ name: 'sourceTest' })} />
                </Row>
              )}
            </Section>
            <Section icon="manage_accounts" title={tr('Perfis')}>
              <Row icon="manage_accounts" title={tr('A ver: {0}', app.profile.name)} subtitle={tr('{0} perfis · favoritos, recentes e "continuar a ver" são de cada perfil.', app.profiles.profiles.length)}>
                <Button variant="outlined" label={tr('Gerir perfis')} onPress={() => app.push({ name: 'profiles' })} />
              </Row>
            </Section>
            {!app.profile.kids && <ParentalSection />}
            <Section icon="palette" title={tr('Aparência')}>
              <Row icon="grid_view" title={tr('Filmes e séries')} subtitle={tr('Como mostrar as capas ao abrir uma categoria.')}>
                <Segmented<'grid' | 'list'>
                  className="w-[260px]"
                  value={s.vodLayout}
                  onChange={(vodLayout) => app.setSettings({ ...s, vodLayout })}
                  options={[
                    { value: 'grid', label: tr('Mosaico'), icon: 'grid_view' },
                    { value: 'list', label: tr('Lista'), icon: 'view_list' },
                  ]}
                />
              </Row>
              <Row icon="visibility" title={tr('Modo noite')} subtitle={tr('Cores quentes e menos brilho, para não cansar a vista às escuras. Automático: das 19h às 7h.')}>
                <Segmented<NightMode>
                  className="w-[330px]"
                  focusPrefix="night"
                  value={s.night}
                  onChange={(night) => app.setSettings({ ...s, night })}
                  options={[
                    { value: 'auto', label: tr('Automático') },
                    { value: 'on', label: tr('Ligado') },
                    { value: 'off', label: tr('Desligado') },
                  ]}
                />
              </Row>
              <Row icon="movie" title={tr('Destaque a tocar sozinho')} subtitle={tr('Em Filmes, o filme em destaque começa a passar sem som depois de 3 s.')}>
                <Segmented<string>
                  className="w-[220px]"
                  focusPrefix="heroprev"
                  value={s.heroPreview ? 'on' : 'off'}
                  onChange={(v) => app.setSettings({ ...s, heroPreview: v === 'on' })}
                  options={[
                    { value: 'on', label: tr('Ligado') },
                    { value: 'off', label: tr('Desligado') },
                  ]}
                />
              </Row>
              <VodCountryPrefs />
            </Section>
            <Section icon="translate" title={tr('Idioma')}>
              <Row icon="public" title={tr('Idioma da app')} subtitle={tr('Menus, botões e mensagens.')}>
                <Segmented<Lang> className="w-[300px]" focusPrefix="lang" value={lang()} onChange={setLang} options={languages} />
              </Row>
              <ContentLangPrefs />
            </Section>
            <Section icon="smart_display" title={tr('Leitor')}>
              <Row icon="smart_display" title={tr('Formato do direto')} subtitle={tr('TS abre mais depressa; HLS ajuda em redes instáveis.')}>
                <Segmented<LiveFormat>
                  className="w-[240px]"
                  focusPrefix="fmt"
                  value={s.format}
                  onChange={(format) => app.setSettings({ ...s, format })}
                  options={[
                    { value: 'ts', label: 'TS' },
                    { value: 'm3u8', label: 'HLS' },
                  ]}
                />
              </Row>
              <Row icon="speed" title={tr('Motor de vídeo')} subtitle={avplayAvailable() ? tr('AVPlay é o leitor da Samsung (recomendado).') : tr('AVPlay só existe nas TVs Samsung.')}>
                <Segmented<Engine>
                  className="w-[330px]"
                  value={s.engine}
                  onChange={(engine) => app.setSettings({ ...s, engine })}
                  options={[
                    { value: 'auto', label: tr('Auto') },
                    { value: 'avplay', label: 'AVPlay' },
                    { value: 'html5', label: 'HTML5' },
                  ]}
                />
              </Row>
              <VideoDebugRow />
              <RemoteLogRow />
            </Section>
            {app.client && <GuideSection />}
            <Section icon="high_quality" title={tr('Qualidade de vídeo')}>
              <Row
                icon="high_quality"
                title={tr('Versão dos canais')}
                subtitle={tr('Muitos canais existem em SD, HD, FHD e 4K. Automática toca a melhor e desce sozinha se a rede não aguentar; Poupar dados fica em HD.')}
              >
                <Segmented<QualityMode>
                  className="w-[470px]"
                  focusPrefix="quality"
                  value={s.quality}
                  onChange={(quality) => app.setSettings({ ...s, quality })}
                  options={[
                    { value: 'auto', label: tr('Automática') },
                    { value: 'chosen', label: tr('Como escolhido') },
                    { value: 'saver', label: tr('Poupar dados') },
                  ]}
                />
              </Row>
              <Row
                icon="timer"
                title={tr('Atraso no direto')}
                subtitle={tr('Baixa latência fica mais perto da emissão (bom para desporto), mas pára mais em redes instáveis. Vale a partir do próximo canal.')}
              >
                <Segmented<Latency>
                  className="w-[340px]"
                  focusPrefix="latency"
                  value={s.latency}
                  onChange={(latency) => app.setSettings({ ...s, latency })}
                  options={[
                    { value: 'normal', label: tr('Normal') },
                    { value: 'low', label: tr('Baixa latência') },
                  ]}
                />
              </Row>
            </Section>
            <Section icon="subtitles" title={tr('Legendas')}>
              <SubtitlePrefs />
            </Section>
            <Section icon="search" title={tr('Legendas online')}>
              <SubtitleKeys />
            </Section>
            <Section icon="shield" title={tr('Privacidade')}>
              <Row icon="visibility_off" title={tr('Modo anónimo')} subtitle={tr('Até fechar a app, os canais vistos não ficam no histórico.')}>
                <Segmented<number>
                  className="w-[200px]"
                  value={app.privateMode ? 1 : 0}
                  onChange={(v) => app.setPrivateMode(v === 1)}
                  options={[
                    { value: 0, label: tr('Não') },
                    { value: 1, label: tr('Sim') },
                  ]}
                />
              </Row>
              <Row icon="history" title={tr('Vistos recentemente')} subtitle={recents ? tr('{0} canais no histórico', recents) : tr('Histórico vazio')}>
                <Button
                  variant="outlined"
                  label={tr('Apagar histórico')}
                  disabled={!recents}
                  onPress={() => {
                    app.library?.clearRecents();
                    app.toast(tr('Histórico apagado.'));
                  }}
                />
              </Row>
              <Row icon="replay" title={tr('Apagar "Continuar a ver"')} subtitle={tr('{0} filmes ou episódios a meio', halfway)}>
                <Button
                  variant="outlined"
                  label={tr('Apagar')}
                  disabled={!halfway}
                  onPress={() => {
                    app.progress?.clear();
                    app.toast(tr('"Continuar a ver" apagado.'));
                  }}
                />
              </Row>
              <Row icon="shield" title={tr('Conteúdo para adultos')} subtitle={tr('Canais e filmes de grupos para adultos ou bloqueados com PIN nunca ficam no histórico.')} />
            </Section>
            <Section icon="info" title={tr('Sobre')}>
              <Row icon="info" title={tr('GLOBAL IPTV para Samsung')} subtitle={versionLabel(up)} />
              {up && <UpdateRow />}
              <Row icon="tv" title={tr('Aparelho')} subtitle={deviceLabel()} />
              <NewsRow />
              <ErrorLogRow />
            </Section>
          </div>
        </div>
        </div>
      </div>
    </FocusContext.Provider>
  );
}
