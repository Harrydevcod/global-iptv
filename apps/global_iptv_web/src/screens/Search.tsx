import { toChannel } from './Home';
import { useEffect, useMemo, useRef, useState } from 'react';
import { filterAllowed, useApp } from '../app/state';
import { loadLive } from '../core/liveCache';
import { normalizeForSearch, searchByName } from '../core/search';
import { loadVod } from '../core/vodCache';
import type { Channel, VodItem } from '../core/xtream';
import { AppBar } from '../ui/AppBar';
import { ChannelLogo } from '../ui/ChannelLogo';
import { FocusContext, setFocus, useInitialFocus, useTv } from '../ui/focus';
import { Icon } from '../ui/Icon';
import type { IconName } from '../ui/icons';
import { Spinner } from '../ui/Spinner';
import { TextField } from '../ui/TextField';
import { tr } from '../i18n';
import { formatTime } from '../core/epg';
import { currentGuide, onGuideChange } from '../core/xmltvSource';
import type { ProgramHit } from '../core/xmltv';
import { applySmart, askSmart, looksLikeSentence, SmartError, type SmartQuery, type SmartResults } from '../core/smartSearch';
import { hasAiKey } from '../core/recap';
import { countryByCode, genreLabels } from '../core/categories';
import type { Category } from '../core/xtream';
import { Meta } from '../ui/Meta';

// Pesquisa única: canais, filmes e séries de uma vez (lib/tv/search_screen.dart).

type Kind = 'live' | 'movie' | 'series';
const labels: Record<Kind, string> = { live: 'Canais', movie: 'Filmes', series: 'Séries' };
const icons: Record<Kind, IconName> = { live: 'live_tv', movie: 'movie', series: 'video_library' };

function ResultRow({ title, subtitle, logo, logoName, icon, onPress, focusKey }: { title: string; subtitle?: string; logo: string; logoName?: string; icon: IconName; onPress(): void; focusKey?: string }) {
  const { ref, focused } = useTv<HTMLDivElement>({ focusKey, onEnterPress: onPress });
  return (
    <div ref={ref} onClick={onPress} className="flex items-center h-14 rounded-xl px-4" style={{ background: focused ? 'var(--c-primary-32)' : 'transparent' }}>
      <ChannelLogo url={logo} size={36} fallback={icon} name={icon === 'live_tv' ? logoName ?? title : undefined} />
      <div className="ml-4 flex-1 min-w-0">
        <div className="text-[16px] ellipsis">{title}</div>
        {subtitle && <div className="text-[13px] text-muted ellipsis">{subtitle}</div>}
      </div>
    </div>
  );
}

const sameDay = (d: Date) => new Date().toDateString() === d.toDateString();

export function Search() {
  const app = useApp();
  const client = app.client!;
  const [channels, setChannels] = useState<Channel[] | null>(null);
  const [movies, setMovies] = useState<VodItem[] | null>(null);
  const [series, setSeries] = useState<VodItem[] | null>(null);
  const [failed, setFailed] = useState<Kind[]>([]);
  const cats = useRef<Record<Kind, Category[]>>({ live: [], movie: [], series: [] });
  const [ai, setAi] = useState<{ for: string; busy?: boolean; error?: string; q?: SmartQuery; res?: SmartResults; programs?: ProgramHit[] } | null>(null);
  const [text, setText] = useState('');
  const [query, setQuery] = useState('');
  const timer = useRef<ReturnType<typeof setTimeout>>();
  const { ref, focusKey } = useTv<HTMLDivElement>({ focusable: false, trackChildren: true });
  useInitialFocus('search-field');
  const recents = (app.library?.recents ?? []).slice(0, 8);
  const [guideV, setGuideV] = useState(0);
  useEffect(() => onGuideChange(() => setGuideV((x) => x + 1)), []);
  const guide = currentGuide(client);
  // Canal de cada id do guia (para abrir o canal de um programa encontrado).
  const byGuideId = useMemo(() => {
    const m = new Map<string, Channel>();
    if (!guide || !channels) return m;
    for (const c of channels) {
      const id = guide.idFor(c);
      if (id && !m.has(id)) m.set(id, c);
    }
    return m;
  }, [guide, channels, guideV]);

  useEffect(() => {
    const fail = (k: Kind) => () => setFailed((f) => [...f, k]);
    loadLive(client).then((d) => {
      const ok = filterAllowed(app, d.channels, d.categories);
      cats.current.live = ok.categories;
      setChannels(ok.items);
    }, fail('live'));
    loadVod(client, 'movie').then((d) => {
      const ok = filterAllowed(app, d.items, d.categories);
      cats.current.movie = ok.categories;
      setMovies(ok.items);
    }, fail('movie'));
    loadVod(client, 'series').then((d) => {
      const ok = filterAllowed(app, d.items, d.categories);
      cats.current.series = ok.categories;
      setSeries(ok.items);
    }, fail('series'));
    return () => clearTimeout(timer.current);
  }, []);

  const onText = (v: string) => {
    setText(v);
    clearTimeout(timer.current);
    timer.current = setTimeout(() => setQuery(v), 300);
  };

  const searching = normalizeForSearch(query).length > 0;
  const sentence = searching && looksLikeSentence(query);
  const aiReady = hasAiKey();
  // Pergunta à IA: a frase vira filtros; a procura é feita aqui, no catálogo da TV.
  // Cada pergunta tem um número: uma resposta atrasada de uma pergunta antiga não apaga a nova,
  // e depois de sair do ecrã nada muda nem rouba o foco.
  const askSeq = useRef(0);
  useEffect(() => () => void (askSeq.current = -1), []);
  const askAi = (text: string) => {
    if (!aiReady) return app.push({ name: 'settings' });
    if (ai?.busy && ai.for === text) return;
    const seq = ++askSeq.current;
    setAi({ for: text, busy: true });
    askSmart(text)
      .then((q) => {
        if (seq !== askSeq.current) return;
        const res = applySmart(q, {
          channels: channels ? { items: channels, categories: cats.current.live } : undefined,
          movies: movies ? { items: movies, categories: cats.current.movie } : undefined,
          series: series ? { items: series, categories: cats.current.series } : undefined,
        });
        const programs: ProgramHit[] = [];
        if (guide) for (const term of q.programs) for (const h of guide.search(term)) if (byGuideId.has(h.xmltvId) && programs.length < 40 && !programs.includes(h)) programs.push(h);
        setAi({ for: text, q, res, programs });
        setTimeout(() => setFocus('search-first'), 50);
      })
      .catch((e: unknown) => {
        if (seq !== askSeq.current) return;
        setAi({ for: text, error: smartErrorText(e) });
      });
  };
  const aiDone = ai && ai.for === query && ai.res ? ai : null;
  const results = useMemo(
    () => ({
      live: searching && channels ? searchByName(channels, query, 60) : [],
      movie: searching && movies ? searchByName(movies, query, 60) : [],
      series: searching && series ? searchByName(series, query, 60) : [],
      program: searching && guide ? guide.search(query).filter((h) => byGuideId.has(h.xmltvId)).slice(0, 40) : ([] as ProgramHit[]),
    }),
    [query, channels, movies, series, byGuideId],
  );
  const shown = aiDone ? { ...aiDone.res!, program: aiDone.programs ?? [] } : results;
  const loaded: Record<Kind, boolean> = { live: !!channels, movie: !!movies, series: !!series };
  const status = (['live', 'movie', 'series'] as Kind[]).every((k) => loaded[k] || failed.includes(k))
    ? ''
    : (['live', 'movie', 'series'] as Kind[]).map((k) => (loaded[k] ? `${tr(labels[k])} ✓` : failed.includes(k) ? tr('{0} indisponível', tr(labels[k])) : tr('{0} a carregar…', tr(labels[k])))).join(' · ');
  const order = (['live', 'movie', 'series'] as Kind[]).filter((k) => shown[k].length);
  const total = order.reduce((n, k) => n + shown[k].length, 0) + shown.program.length;
  const now = Date.now();
  const when = (h: ProgramHit) =>
    h.program.start.getTime() <= now ? tr('Agora') : `${sameDay(h.program.start) ? '' : tr('Amanhã') + ' '}${formatTime(h.program.start)}`;

  return (
    <FocusContext.Provider value={focusKey}>
      <div ref={ref} className="w-full h-full flex flex-col">
        <AppBar title={tr('Pesquisar')} onBack={app.back} />
        <div className="flex-1 min-h-0 flex flex-col" style={{ padding: 24 }}>
          <TextField
            focusKey="search-field"
            icon="search"
            label={guide ? tr('Canal, filme, série ou programa') : tr('Canal, filme ou série')}
            value={text}
            onChange={onText}
            onSubmit={() => {
              clearTimeout(timer.current);
              setQuery(text);
              // Frase ditada ao microfone ou escrita: pergunta logo à IA.
              if (looksLikeSentence(text) && aiReady) askAi(text);
              else setTimeout(() => setFocus('search-first'), 50);
            }}
          />
          {status && (
            <div className="mt-2 flex items-center text-[14px] text-muted">
              <Spinner size={14} />
              <span className="ml-2">{status}</span>
            </div>
          )}
          <div className="mt-3 flex-1 min-h-0 overflow-y-auto">
            {!searching ? (
              <>
                <div className="px-4 pt-4 text-[15px] text-muted">{tr('Escreva o nome de um canal, filme ou série. Os resultados aparecem enquanto escreve.')}</div>
                {recents.length > 0 && (
                  <>
                    <div className="flex items-center px-4 pt-6 pb-1 text-[15px] font-semibold text-muted">
                      <Icon name="history" size={18} className="mr-2" />
                      {tr('Vistos recentemente')}
                    </div>
                    {recents.map((r, i) => (
                      <ResultRow key={r.id} title={r.name} logo={r.logo} icon="live_tv" onPress={() => app.push({ name: 'player', channels: recents.map(toChannel), index: i })} />
                    ))}
                  </>
                )}
              </>
            ) : null}
            {sentence && (
              <ResultRow
                focusKey={aiDone ? undefined : 'search-ai'}
                title={ai?.for === query && ai.busy ? tr('A perguntar à IA…') : tr('Perguntar à IA: “{0}”', query.trim())}
                subtitle={
                  ai?.for === query && ai.error
                    ? ai.error
                    : aiReady
                      ? tr('Percebe pedidos como “comédias portuguesas recentes” ou “o jogo do Benfica hoje”.')
                      : tr('Precisa de uma chave Gemini ou Groq: Definições > Chaves de API.')
                }
                logo=""
                icon="auto_awesome"
                onPress={() => askAi(query)}
              />
            )}
            {aiDone?.q && <AiFilters q={aiDone.q} />}
            {!searching ? null : !total && !status ? (sentence && !aiDone ? null :
              <div className="pt-10 text-center text-[15px] text-muted">{tr('Nada encontrado para “{0}”.', query.trim())}</div>
            ) : (
              order.map((k, ki) => (
                <div key={k}>
                  <div className="flex items-center px-4 pt-4 pb-1 text-[15px] font-semibold text-muted">
                    <Icon name={icons[k]} size={18} className="mr-2" />
                    {tr(labels[k])} ({shown[k].length})
                  </div>
                  {k === 'live'
                    ? shown.live.map((c, i) => (
                        <ResultRow
                          key={c.id}
                          focusKey={ki === 0 && i === 0 ? 'search-first' : undefined}
                          title={c.name}
                          logo={c.logo}
                          icon="live_tv"
                          onPress={() => app.push({ name: 'player', channels: shown.live, index: i })}
                        />
                      ))
                    : shown[k].map((it, i) => (
                        <ResultRow
                          key={it.id}
                          focusKey={ki === 0 && i === 0 ? 'search-first' : undefined}
                          title={it.name}
                          logo={it.cover}
                          icon={icons[k]}
                          onPress={() => app.push({ name: 'details', item: it })}
                        />
                      ))}
                </div>
              ))
            )}
            {searching && shown.program.length > 0 && (
              <div>
                <div className="flex items-center px-4 pt-4 pb-1 text-[15px] font-semibold text-muted">
                  <Icon name="calendar_today" size={18} className="mr-2" />
                  {tr('Programas')} ({shown.program.length})
                </div>
                {shown.program.map((h, i) => {
                  const ch = byGuideId.get(h.xmltvId)!;
                  return (
                    <ResultRow
                      key={h.xmltvId + h.program.start.getTime()}
                      focusKey={!order.length && i === 0 ? 'search-first' : undefined}
                      title={h.program.title}
                      subtitle={`${when(h)} · ${ch.name}`}
                      logo={ch.logo}
                      logoName={ch.name}
                      icon="live_tv"
                      onPress={() => app.push({ name: 'player', channels: [ch], index: 0 })}
                    />
                  );
                })}
              </div>
            )}
          </div>
        </div>
      </div>
    </FocusContext.Provider>
  );
}

/** O que a IA percebeu do pedido, para a pessoa confirmar. */
function AiFilters({ q }: { q: SmartQuery }) {
  const kinds = q.kinds.map((k) => tr(labels[k]));
  const countries = q.countries.map((c) => countryByCode(c)?.name ?? c);
  const genres = q.channelGenres.map((g) => tr(genreLabels[g]));
  const years = q.yearFrom || q.yearTo ? `${q.yearFrom ?? '…'}–${q.yearTo ?? '…'}` : '';
  return (
    <div className="flex items-center px-4 pt-3 pb-1 text-[14px] text-[var(--c-dim)]">
      <Icon name="auto_awesome" size={18} className="mr-2 flex-none" style={{ color: 'var(--c-primary)' }} />
      <Meta parts={[...kinds, ...genres, ...countries, years, q.minRating ? tr('nota {0}+', q.minRating) : '']} />
    </div>
  );
}

function smartErrorText(e: unknown): string {
  const r = e instanceof SmartError ? e.reason : 'rede';
  if (r === 'sem-chave') return tr('Falta a chave Gemini ou Groq em Definições > Chaves de API.');
  if (r === 'chave') return tr('A chave de IA foi recusada. Verifique-a em Definições > Chaves de API.');
  if (r === 'limite') return tr('A IA tem demasiados pedidos agora. Espere um minuto e tente outra vez.');
  if (r === 'tempo') return tr('A IA demorou demasiado a responder. Tente outra vez.');
  if (r === 'percebeu') return tr('A IA não percebeu o pedido. Experimente dizer de outra forma.');
  if (r === 'servico') return tr('A IA não respondeu ({0}). Tente outra vez.', String((e as SmartError).status ?? ''));
  return tr('Sem ligação à IA. Verifique a internet e tente outra vez.');
}
