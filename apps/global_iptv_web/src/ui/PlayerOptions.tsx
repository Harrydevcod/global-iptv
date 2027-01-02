import { useEffect, useState, type ReactNode } from 'react';
import { useBack } from '../app/back';
import { saveAspect } from '../core/aspectPrefs';
import { video, type Aspect, type Tracks } from '../player';
import { tr } from '../i18n';
import { doesFocusableExist, FocusContext, setFocus, useTv } from './focus';
import { Icon } from './Icon';
import type { IconName } from './icons';
import { Spinner } from './Spinner';
import { findSubtitleFiles, readUsbFile, UsbError, type UsbFile } from '../platform/usb';
import { decodeSubtitle, matchScore, parseSubtitles } from '../subtitles/parse';
import { configuredProviders, describeError, loadSubtitleSettings, queryFromTitle, searchAll, type SubtitleResult } from '../subtitles/online';
import { engines } from '../subtitles/translate';
import { showSubtitle, startTranslation, translateJob } from '../subtitles/translateJob';
import { lang } from '../i18n';
import { loginRelay } from '../core/phoneLogin';
import { parsePhoneSubtitle } from '../subtitles/phone';
import { PhonePanel } from '../screens/PhoneLoginPanel';
import type { SubtitleDoc } from '../subtitles/online';

// Painel de opções do leitor (lib/tv/player_options.dart): áudio, legendas,
// sincronizar, proporção, favorito e estatísticas. O vídeo continua por trás.

const aspectLabels: Record<Aspect, string> = { fit: 'Ajustar', fill: 'Preencher', wide: '16:9', classic: '4:3' };

function Header({ children }: { children: ReactNode }) {
  return <div className="mt-4 mb-1 px-3 text-[14px] font-semibold text-muted">{children}</div>;
}

function Note({ children }: { children: ReactNode }) {
  return <div className="px-3 py-1 text-[13px] text-muted">{children}</div>;
}

function Option({ label, selected, onPress, icon, focusKey, sub, more }: { label: string; selected?: boolean; onPress(): void; icon?: IconName; focusKey?: string; sub?: string; more?: boolean }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div
      ref={ref}
      onClick={onPress}
      className="flex items-center min-h-[40px] rounded-xl px-3 my-[2px]"
      style={{ background: focused ? 'var(--c-surface-focus)' : 'transparent', boxShadow: focused ? '0 0 0 3px var(--c-white)' : undefined }}
    >
      <div className="w-6 flex-none">
        {icon ? <Icon name={icon} size={20} /> : selected ? <Icon name="check" size={20} style={{ color: 'var(--c-accent)' }} /> : null}
      </div>
      <div className="ml-2 min-w-0 flex-1">
        <div className="text-[15px] ellipsis" style={{ color: selected ? 'var(--c-accent)' : undefined, fontWeight: selected ? 700 : 400 }}>{label}</div>
        {sub && <div className="text-[13px] text-muted line-clamp-2">{sub}</div>}
      </div>
      {more && <Icon name="chevron_right" size={22} className="flex-none text-muted" />}
    </div>
  );
}

function Step({ label, onPress, focusKey }: { label: string; onPress(): void; focusKey?: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div
      ref={ref}
      onClick={onPress}
      className="inline-flex items-center justify-center h-9 rounded-full px-3 mr-2 mb-2 text-[14px]"
      style={{ border: '1px solid var(--c-white-30)', background: focused ? 'var(--c-primary-container)' : 'transparent', boxShadow: focused ? '0 0 0 3px var(--c-white)' : undefined }}
    >
      {label}
    </div>
  );
}

export function formatDelay(ms: number): string {
  if (!ms) return tr('Sem atraso');
  const s = (Math.abs(ms) / 1000).toFixed(1).replace('.', ',');
  return ms > 0 ? tr('Legenda {0} s mais tarde', s) : tr('Legenda {0} s mais cedo', s);
}

export interface PlayerOptionsProps {
  /** Chave para guardar a proporção (ex.: live:123 ou vod). */
  aspectKey: string;
  /** Título do filme/episódio: liga "Abrir da pen/disco USB" e ordena as legendas por ele. */
  title?: string;
  favorite?: { on: boolean; toggle(): void };
  /** Versões do mesmo canal (SD/HD/FHD/4K) para escolher. */
  versions?: { id: string; label: string; selected: boolean }[];
  onVersion?(id: string): void;
  statsOn: boolean;
  onStats(on: boolean): void;
  onClose(): void;
}

export function PlayerOptions({ aspectKey, title, favorite, versions, onVersion, statsOn, onStats, onClose }: PlayerOptionsProps) {
  const [view, setView] = useState<'main' | 'subs' | 'usb' | 'online' | 'translate'>('main');
  const [phone, setPhone] = useState(false);
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusKey: 'player-options', isFocusBoundary: true, trackChildren: true, focusable: true, scroll: false });
  const [tracks, setTracks] = useState<Tracks>(() => video.tracks());
  const [state, setState] = useState(video.state);

  // As faixas podem aparecer só depois de o vídeo começar.
  useEffect(() => {
    // Faixas que aparecem depois de abrir; de 2 em 2 s chega (cada leitura pesa na TV).
    const t = setInterval(() => setTracks(video.tracks()), 2000);
    const off = video.subscribe(setState);
    const f = setTimeout(() => setFocus(['opt-first', 'opt-subs'].find((k) => doesFocusableExist(k)) ?? 'opt-aspect'), 0);
    return () => {
      clearInterval(t);
      clearTimeout(f);
      off();
    };
  }, []);

  useBack(() => {
    onClose();
    return true;
  });

  // Ao voltar de uma lista, o foco fica na linha "Legendas".
  const back = () => {
    setView('main');
    setTimeout(() => setFocus('opt-subs'), 0);
  };

  const pickAudio = (id: number) => {
    video.selectAudio(id);
    setTimeout(() => setTracks(video.tracks()), 300);
  };
  const pickText = (id: number) => {
    video.selectText(id);
    setTimeout(() => setTracks(video.tracks()), 300);
    back();
  };
  const delay = (ms: number) => video.setSubtitleDelay(Math.round(ms / 100) * 100);
  const textId = state.external ? -2 : tracks.textId;
  const subtitlesOn = textId !== -1;
  let first = true;
  const fk = () => {
    if (!first) return undefined;
    first = false;
    return 'opt-first';
  };

  return (
    <FocusContext.Provider value={focusKey}>
      <div
        ref={ref}
        className="absolute right-0 top-0 h-full w-[380px] overflow-y-auto px-4 py-6"
        style={{ background: 'var(--c-bg-94)', borderLeft: '1px solid var(--c-white-13)', zIndex: 30 }}
      >
        {view === 'usb' ? (
          <UsbPicker title={title ?? ''} onDone={back} />
        ) : view === 'translate' ? (
          <TranslateView onDone={back} />
        ) : view === 'online' ? (
          <OnlinePicker title={title ?? ''} onDone={back} />
        ) : view === 'subs' ? (
          <SubtitleList
            tracks={tracks}
            textId={textId}
            external={state.external}
            files={title !== undefined}
            onPick={pickText}
            onView={setView}
            onPhone={() => setPhone(true)}
            onDone={back}
          />
        ) : (
        <>
        <div className="flex items-center px-3">
          <Icon name="tune" size={24} />
          <span className="ml-3 text-[20px] font-bold">{tr('Opções')}</span>
        </div>

        <Header>{tr('Áudio')}</Header>
        {tracks.audio.length < 2 ? (
          <Note>{tracks.audio.length ? tracks.audio[0].label : tr('Faixa única')}</Note>
        ) : (
          tracks.audio.map((t) => <Option key={`a${t.id}`} focusKey={fk()} label={t.label} selected={t.id === tracks.audioId} onPress={() => pickAudio(t.id)} />)
        )}

        <Header>{tr('Legendas')}</Header>
        {tracks.text.length || state.external || title !== undefined ? (
          <Option
            focusKey="opt-subs"
            icon={subtitlesOn ? 'subtitles' : 'subtitles_off'}
            label={state.external ?? tracks.text.find((t) => t.id === textId)?.label ?? tr('Desligadas')}
            sub={tracks.text.length ? tr('{0} no vídeo · escolher ou procurar', tracks.text.length) : tr('Escolher ou procurar')}
            more
            onPress={() => setView('subs')}
          />
        ) : (
          <Note>{tr('Este vídeo não traz legendas.')}</Note>
        )}

        {subtitlesOn && (
          <>
            <Header>{tr('Sincronizar legenda')}</Header>
            <Note>{formatDelay(state.subtitleDelay)}</Note>
            <div className="px-3 pt-1 flex flex-wrap">
              {[-500, -100, 100, 500].map((d) => (
                <Step key={d} label={`${d > 0 ? '+' : '−'}${(Math.abs(d) / 1000).toFixed(1).replace('.', ',')} s`} onPress={() => delay(state.subtitleDelay + d)} />
              ))}
              {state.subtitleDelay !== 0 && <Step label={tr('Repor')} onPress={() => delay(0)} />}
            </div>
            <Note>{tr('− se a legenda vem atrasada, + se vem adiantada.')}</Note>
          </>
        )}

        {versions && versions.length > 1 && (
          <>
            <Header>{tr('Qualidade de vídeo')}</Header>
            {versions.map((v) => (
              <Option key={`v${v.id}`} label={v.label} selected={v.selected} onPress={() => onVersion?.(v.id)} />
            ))}
          </>
        )}

        <Header>{tr('Proporção')}</Header>
        {video.aspects().map((a, i) => (
          <Option
            key={a}
            focusKey={i === 0 ? 'opt-aspect' : undefined}
            label={tr(aspectLabels[a])}
            selected={state.aspect === a}
            onPress={() => {
              video.setAspect(a);
              saveAspect(aspectKey, a);
            }}
          />
        ))}

        {favorite && (
          <>
            <Header>{tr('Favorito')}</Header>
            <Option
              icon={favorite.on ? 'star' : 'star_border'}
              label={favorite.on ? tr('Remover dos favoritos') : tr('Adicionar aos favoritos')}
              onPress={favorite.toggle}
            />
          </>
        )}

        <Header>{tr('Som')}</Header>
        <Option
          icon="refresh"
          label={tr('Recuperar o som')}
          sub={tr('Sem som? Volta a ligar o áudio e, se for preciso, o vídeo.')}
          onPress={() => {
            video.recoverAudio();
            onClose();
          }}
        />

        <Header>{tr('Informação')}</Header>
        <Option
          icon="speed"
          label={statsOn ? tr('Esconder estatísticas') : tr('Estatísticas do vídeo')}
          sub={tr('Resolução, débito, reserva, imagens perdidas')}
          onPress={() => onStats(!statsOn)}
        />
        </>
        )}
      </div>
      {phone && (
        <PhonePanel<SubtitleDoc>
          title={tr('Legenda pelo telemóvel')}
          steps={[
            tr('1. Aponte a câmara do telemóvel ao código QR.'),
            tr('2. Escolha o ficheiro .srt, .vtt ou .zip no telemóvel.'),
            tr('3. Carregue em "Enviar para a TV". A legenda aparece no filme.'),
          ]}
          busyText={tr('Legenda recebida.')}
          mode="sub"
          parse={parsePhoneSubtitle}
          onData={async (doc) => {
            void showSubtitle(doc.cues, doc.label, lang() === 'en');
            setPhone(false);
            return null;
          }}
          onClose={() => setPhone(false)}
        />
      )}
    </FocusContext.Provider>
  );
}

/** Lista de legendas (aberta a partir da linha "Legendas" das opções). */
function SubtitleList({
  tracks,
  textId,
  external,
  files,
  onPick,
  onView,
  onPhone,
  onDone,
}: {
  tracks: Tracks;
  textId: number;
  external: string | null;
  files: boolean;
  onPick(id: number): void;
  onView(v: 'online' | 'usb' | 'translate'): void;
  onPhone(): void;
  onDone(): void;
}) {
  useBack(() => {
    onDone();
    return true;
  });
  useEffect(() => {
    const f = setTimeout(() => setFocus('subs-current'), 0);
    return () => clearTimeout(f);
  }, []);
  const current = external ? -2 : textId;
  const key = (id: number) => (id === current ? 'subs-current' : undefined);
  return (
    <>
      <div className="flex items-center px-3">
        <Icon name="subtitles" size={24} />
        <span className="ml-3 text-[20px] font-bold">{tr('Legendas')}</span>
      </div>
      <Header>{tr('Do vídeo')}</Header>
      <Option focusKey={key(-1)} label={tr('Desligadas')} selected={current === -1} onPress={() => onPick(-1)} />
      {tracks.text.map((t) => (
        <Option key={`t${t.id}`} focusKey={key(t.id)} label={t.label} selected={t.id === current} onPress={() => onPick(t.id)} />
      ))}
      {!tracks.text.length && <Note>{tr('Este vídeo não traz legendas.')}</Note>}
      {external && (
        <>
          <Header>{tr('Ficheiro de legenda')}</Header>
          <Option focusKey={key(-2)} label={external} selected onPress={onDone} />
          <Option icon="translate" label={lang() === 'en' ? tr('Traduzir para inglês') : tr('Traduzir para português')} sub={tr('Com IA (Gemini ou Groq)')} onPress={() => onView('translate')} />
        </>
      )}
      {files && (
        <>
          <Header>{tr('Mais legendas')}</Header>
          <Option icon="search" label={tr('Procurar legendas online')} sub="OpenSubtitles · SubDL" onPress={() => onView('online')} />
          <Option icon="usb" label={tr('Abrir da pen / disco USB')} sub={tr('Ficheiros .srt ou .vtt')} onPress={() => onView('usb')} />
          {loginRelay && <Option icon="qr_code" label={tr('Enviar do telemóvel')} sub={tr('Escolha o ficheiro no telemóvel com um QR')} onPress={onPhone} />}
        </>
      )}
      <Note>{tr('Línguas preferidas: Definições > Legendas.')}</Note>
      <Option icon="arrow_back" label={tr('Voltar')} onPress={onDone} />
    </>
  );
}

/** Línguas das Definições para procurar online (ou as de sempre, se não houver nenhuma). */
function onlineLangs(): string[] {
  const l = loadSubtitleSettings().langs;
  return l.length ? l : ['pt-pt', 'pt-br', 'en'];
}

const usbMessages: Record<UsbError['problem'], string> = {
  'no-api': 'Só funciona na TV Samsung.',
  'no-permission': 'Esta instalação ainda não pode ler a pen. Instale a versão nova pelo PC (só uma vez).',
  'no-usb': 'Não encontrei nenhuma pen ou disco. Ligue-o à TV e tente de novo.',
};

/** Lista as legendas da pen/disco, as mais parecidas com o título primeiro. */
function UsbPicker({ title, onDone }: { title: string; onDone(): void }) {
  const [files, setFiles] = useState<UsbFile[] | null>(null);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const [round, setRound] = useState(0);

  useBack(() => {
    onDone();
    return true;
  });

  useEffect(() => {
    let alive = true;
    setFiles(null);
    setError('');
    findSubtitleFiles()
      .then((all) => {
        if (!alive) return;
        const sorted = all
          .map((f) => ({ f, s: matchScore(f.path, title) }))
          .sort((a, b) => b.s - a.s || a.f.path.localeCompare(b.f.path))
          .slice(0, 80)
          .map((x) => x.f);
        setFiles(sorted);
        setTimeout(() => setFocus(sorted.length ? 'usb-0' : 'usb-retry'), 0);
      })
      .catch((e) => {
        if (!alive) return;
        setError(tr(usbMessages[e instanceof UsbError ? e.problem : 'no-usb']));
        setFiles([]);
        setTimeout(() => setFocus('usb-retry'), 0);
      });
    return () => {
      alive = false;
    };
  }, [round]);

  const open = async (f: UsbFile) => {
    setBusy(true);
    setError('');
    try {
      const cues = parseSubtitles(decodeSubtitle(await readUsbFile(f)));
      if (!cues.length) throw new Error('vazio');
      void showSubtitle(cues, f.name, lang() === 'en');
      onDone();
    } catch {
      setError(tr('Não consegui ler esta legenda. Escolha outro ficheiro.'));
    } finally {
      setBusy(false);
    }
  };

  return (
    <>
      <div className="flex items-center px-3">
        <Icon name="usb" size={24} />
        <span className="ml-3 text-[20px] font-bold">{tr('Legenda da pen / disco')}</span>
      </div>
      {files === null || busy ? (
        <div className="mt-6 flex items-center px-3 text-[14px] text-muted">
          <Spinner size={24} />
          <span className="ml-3">{busy ? tr('A abrir…') : tr('A procurar legendas…')}</span>
        </div>
      ) : (
        <>
          {error && <div className="mt-3 px-3 text-[14px] text-[var(--c-danger)]">{error}</div>}
          {!error && !files.length && <Note>{tr('Não há ficheiros .srt ou .vtt na pen.')}</Note>}
          {files.map((f, i) => {
            const dir = f.path.slice(0, Math.max(0, f.path.length - f.name.length - 1));
            return <Option key={f.path} focusKey={`usb-${i}`} label={f.name} sub={dir || tr('Pasta principal')} onPress={() => void open(f)} />;
          })}
          <Option focusKey="usb-retry" icon="refresh" label={tr('Procurar de novo')} onPress={() => setRound((r) => r + 1)} />
        </>
      )}
    </>
  );
}

/** Procura no OpenSubtitles/SubDL com as chaves de Definições > Legendas online. */
function OnlinePicker({ title, onDone }: { title: string; onDone(): void }) {
  const providers = configuredProviders();
  const [results, setResults] = useState<SubtitleResult[] | null>(null);
  const [errors, setErrors] = useState<string[]>([]);
  const [busy, setBusy] = useState('');
  const [queryTitle, setQueryTitle] = useState(() => queryFromTitle(title).title);

  useBack(() => {
    onDone();
    return true;
  });

  useEffect(() => {
    if (!providers.length) {
      setTimeout(() => setFocus('online-back'), 0);
      return;
    }
    let alive = true;
    void (async () => {
      const clean = queryFromTitle(title, onlineLangs());
      let { results: r, errors: e } = await searchAll(clean, providers);
      // Nada com o título limpo: tenta com as siglas (podem fazer parte do nome).
      const raw = queryFromTitle(title, onlineLangs(), true);
      if (!r.length && raw.title !== clean.title && alive) {
        setQueryTitle(raw.title);
        ({ results: r, errors: e } = await searchAll(raw, providers));
      }
      return { results: r, errors: e };
    })().then(({ results: r, errors: e }) => {
      if (!alive) return;
      setResults(r.slice(0, 60));
      setErrors(e);
      setTimeout(() => setFocus(r.length ? 'online-0' : 'online-back'), 0);
    });
    return () => {
      alive = false;
    };
  }, []);

  const pick = async (r: SubtitleResult) => {
    setBusy(r.name);
    setErrors([]);
    try {
      const doc = await r.provider.download(r);
      if (!doc.cues.length) throw new Error('vazia');
      void showSubtitle(doc.cues, doc.label, lang() === 'en');
      onDone();
    } catch (e) {
      setErrors([describeError(e)]);
      setBusy('');
    }
  };

  return (
    <>
      <div className="flex items-center px-3">
        <Icon name="search" size={24} />
        <span className="ml-3 text-[20px] font-bold">{tr('Legendas online')}</span>
      </div>
      <Note>{queryTitle}</Note>
      {!providers.length ? (
        <Note>{tr('Ponha a chave grátis do OpenSubtitles ou do SubDL em Definições > Legendas online.')}</Note>
      ) : results === null || busy ? (
        <div className="mt-6 flex items-center px-3 text-[14px] text-muted">
          <Spinner size={24} />
          <span className="ml-3 ellipsis">{busy ? tr('A descarregar {0}…', busy) : tr('A procurar…')}</span>
        </div>
      ) : (
        <>
          {errors.map((e) => (
            <div key={e} className="mt-2 px-3 text-[13px] text-[var(--c-danger)]">{e}</div>
          ))}
          {!results.length && <Note>{tr('Nenhuma legenda encontrada.')}</Note>}
          {results.map((r, i) => (
            <Option key={`${r.provider.id}${r.handle}`} focusKey={`online-${i}`} label={r.name} sub={`${r.language} · ${r.provider.name}${r.downloads ? ` · ${r.downloads}↓` : ''}`} onPress={() => void pick(r)} />
          ))}
        </>
      )}
      <Option focusKey="online-back" icon="arrow_back" label={tr('Voltar')} onPress={onDone} />
    </>
  );
}

/** Traduz a legenda de ficheiro em uso, lote a lote, com a chave de IA do cliente. */
function TranslateView({ onDone }: { onDone(): void }) {
  const settings = loadSubtitleSettings();
  const [job, setJob] = useState(translateJob.get());
  useEffect(() => translateJob.subscribe(setJob), []);

  // Voltar fecha o painel e a tradução continua; só "Cancelar" a pára.
  useBack(() => {
    onDone();
    return true;
  });

  useEffect(() => {
    setTimeout(() => setFocus('translate-stop'), 0);
    if (!settings.aiKey || translateJob.get().running) return;
    translateJob.clear();
    const en = lang() === 'en';
    void startTranslation(engines[settings.aiEngine], settings.aiKey, en ? 'English' : 'português de Portugal', en ? 'EN' : 'PT');
  }, []);

  const { done, total, running, error, note } = job;
  return (
    <>
      <div className="flex items-center px-3">
        <Icon name="translate" size={24} />
        <span className="ml-3 text-[20px] font-bold">{tr('Traduzir legenda')}</span>
      </div>
      {!settings.aiKey ? (
        <Note>{tr('Ponha a chave grátis do Gemini ou do Groq em Definições > Chaves de API.')}</Note>
      ) : error ? (
        <div className="mt-3 px-3 text-[14px] text-[var(--c-danger)]">{error}</div>
      ) : (
        <>
          <div className="mt-4 flex items-center px-3 text-[14px] text-muted">
            {running && <Spinner size={24} />}
            <span className={running ? 'ml-3' : ''}>
              {note || (total ? tr('A traduzir {0} de {1} falas…', done, total) : tr('A traduzir…'))}
            </span>
          </div>
          <div className="mx-3 mt-3 h-[6px] rounded bg-[var(--c-white-20)]">
            <div className="h-[6px] rounded bg-primary-fill" style={{ width: `${total ? Math.round((done / total) * 100) : 0}%` }} />
          </div>
          {running && <Note>{tr('As falas já traduzidas aparecem logo no vídeo. Pode fechar o painel e continuar a ver; o progresso fica no canto do ecrã.')}</Note>}
        </>
      )}
      <Option
        focusKey="translate-stop"
        icon={running ? 'close' : 'arrow_back'}
        label={running ? tr('Cancelar') : tr('Voltar')}
        onPress={() => {
          if (running) translateJob.cancel();
          onDone();
        }}
      />
    </>
  );
}

/** Progresso da tradução no canto do leitor (com o painel fechado). */
export function TranslateBadge() {
  const [job, setJob] = useState(translateJob.get());
  const [show, setShow] = useState(false);
  useEffect(() => translateJob.subscribe(setJob), []);
  useEffect(() => {
    if (job.running) return setShow(true);
    if (!job.note && !job.error) return setShow(false);
    setShow(true);
    const t = setTimeout(() => setShow(false), 6000);
    return () => clearTimeout(t);
  }, [job.running, job.note, job.error]);
  if (!show) return null;
  const pct = job.total ? Math.round((job.done / job.total) * 100) : 0;
  return (
    <div className="absolute right-8 bottom-8 w-[300px] rounded-xl px-4 py-3 pointer-events-none" style={{ background: 'var(--c-bg-87)', border: '1px solid var(--c-white-13)', zIndex: 26 }}>
      <div className="flex items-center text-[14px]">
        <Icon name="translate" size={20} style={{ color: job.error ? 'var(--c-danger)' : 'var(--c-accent)' }} />
        <span className="ml-2 font-semibold truncate">
          {job.error ? tr('A tradução falhou') : job.running ? tr('A traduzir a legenda: {0}%', pct) : tr('Legenda traduzida')}
        </span>
      </div>
      {(job.error || job.note) && <div className="mt-1 text-[13.5px] text-muted">{[job.error, job.note].filter(Boolean).join(" ")}</div>}
      {job.running && (
        <div className="mt-2 h-[5px] rounded bg-[var(--c-white-20)]">
          <div className="h-[5px] rounded bg-accent" style={{ width: `${pct}%` }} />
        </div>
      )}
    </div>
  );
}

/** Janela de estatísticas (canto superior esquerdo), atualizada a cada segundo. */
export function StatsOverlay() {
  const [rows, setRows] = useState<[string, string][]>(() => video.stats());
  useEffect(() => {
    const t = setInterval(() => setRows(video.stats()), 1000);
    return () => clearInterval(t);
  }, []);
  return (
    <div className="absolute left-8 top-8 rounded-xl px-4 py-3 text-[13px]" style={{ background: 'var(--c-bg-85)', zIndex: 25, minWidth: 260 }}>
      {rows.map(([k, v]) => (
        <div key={k} className="flex">
          <span className="w-[130px] text-muted">{tr(k)}</span>
          <span className="font-bold">{v}</span>
        </div>
      ))}
    </div>
  );
}

/** Legenda por cima do vídeo (só em ecrã inteiro). */
export function SubtitleOverlay() {
  const [s, setS] = useState(video.state);
  useEffect(() => video.subscribe(setS), []);
  if (!s.active || !s.subtitle || s.rect.w < 1280) return null;
  return (
    <div className="absolute left-0 bottom-[60px] w-full flex justify-center pointer-events-none" style={{ zIndex: 20 }}>
      <div
        className="max-w-[1000px] rounded-lg px-4 py-1 text-center text-[30px] leading-[38px]"
        style={{ background: 'var(--c-black-55)', textShadow: '0 0 4px var(--c-black), 0 0 2px var(--c-black)', whiteSpace: 'pre-line' }}
      >
        {s.subtitle}
      </div>
    </div>
  );
}
