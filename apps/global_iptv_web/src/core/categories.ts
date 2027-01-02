// Porte de apps/global_iptv/lib/core/category_info.dart: país e tipo de cada categoria.
import { looksAdult, normalizeForSearch } from './search';

export interface CategoryCountry {
  code: string;
  name: string;
  region: string;
}

export const categoryRegions = [
  'Lusófonos',
  'Europa',
  'América do Norte',
  'América Latina e Caraíbas',
  'África',
  'Médio Oriente e mundo árabe',
  'Ásia',
  'Oceânia',
  'Internacional',
];

export const otherCountry: CategoryCountry = { code: '', name: 'Outros', region: 'Internacional' };

const table = `CV;Cabo Verde;L;cabo verde,cape verde,cap vert,caboverde
PT;Portugal;L;portugal,portuguese,portugues,tuga
BR;Brasil;L;brasil,brazil,bresil,brasileiro,brazilian
AO;Angola;L;angola
MZ;Moçambique;L;mocambique,mozambique
GW;Guiné-Bissau;L;guine bissau,guinea bissau
ST;São Tomé e Príncipe;L;sao tome
TL;Timor-Leste;L;timor
GB;Reino Unido;E;uk,united kingdom,england,britain,british,reino unido,scotland,wales
IE;Irlanda;E;ireland,irlanda,irish
ES;Espanha;E;spain,espana,espanha,spanish,espanol
FR;França;E;france,franca,french,francais
DE;Alemanha;E;germany,deutschland,alemanha,german,deutsch
AT;Áustria;E;austria,osterreich
CH;Suíça;E;switzerland,suica,schweiz,suisse,swiss
IT;Itália;E;italy,italia,italian,italiano
NL;Países Baixos;E;netherlands,holland,nederland,paises baixos,dutch,holanda
BE;Bélgica;E;belgium,belgique,belgica
LU;Luxemburgo;E;luxembourg,luxemburgo
DK;Dinamarca;E;denmark,danmark,dinamarca,danish
SE;Suécia;E;sweden,sverige,suecia,swedish
NO;Noruega;E;norway,norge,noruega
FI;Finlândia;E;finland,suomi,finlandia
IS;Islândia;E;iceland,islandia
PL;Polónia;E;poland,polska,polonia,polish
CZ;Chéquia;E;czech,czechia,cesko,chequia
SK;Eslováquia;E;slovakia,slovensko,eslovaquia
HU;Hungria;E;hungary,magyar,hungria
RO;Roménia;E;romania,romenia,romanian
BG;Bulgária;E;bulgaria
GR;Grécia;E;greece,greek,grecia,hellas
CY;Chipre;E;cyprus,chipre
MT;Malta;E;malta
AL;Albânia;E;albania,shqip,albanian
XK;Kosovo;E;kosovo
RS;Sérvia;E;serbia,srbija,servia
HR;Croácia;E;croatia,hrvatska,croacia
BA;Bósnia;E;bosnia
SI;Eslovénia;E;slovenia,eslovenia
MK;Macedónia do Norte;E;macedonia
ME;Montenegro;E;montenegro
YU;Balcãs (ex-Jugoslávia);E;ex yu,exyu,balkan,balkans,balcas,yugoslavia
RU;Rússia;E;russia,russian,rossiya,russia
UA;Ucrânia;E;ukraine,ucrania,ukrainian
BY;Bielorrússia;E;belarus
LT;Lituânia;E;lithuania,lituania
LV;Letónia;E;latvia,letonia
EE;Estónia;E;estonia
MD;Moldávia;E;moldova
GE;Geórgia;E;georgia
AM;Arménia;E;armenia,armenian
AZ;Azerbaijão;E;azerbaijan
TR;Turquia;E;turkey,turkiye,turquia,turkish,turk
NS;Nórdicos;E;nordic,scandinavia,scandinavian,nordicos
US;Estados Unidos;N;usa,united states,estados unidos,america,american
CA;Canadá;N;canada,canadian,quebec
MX;México;S;mexico
LA;América Latina;S;latino,latin,latam,latinoamerica,america latina,hispano,hispanic
AR;Argentina;S;argentina
CO;Colômbia;S;colombia
CL;Chile;S;chile
PE;Peru;S;peru
VE;Venezuela;S;venezuela
EC;Equador;S;ecuador,equador
BO;Bolívia;S;bolivia
PY;Paraguai;S;paraguay,paraguai
UY;Uruguai;S;uruguay,uruguai
CR;Costa Rica;S;costa rica
PA;Panamá;S;panama
GT;Guatemala;S;guatemala
HN;Honduras;S;honduras
SV;El Salvador;S;el salvador
NI;Nicarágua;S;nicaragua
CU;Cuba;S;cuba
DO;República Dominicana;S;dominicana,dominican
PR;Porto Rico;S;puerto rico,porto rico
HT;Haiti;S;haiti
JM;Jamaica;S;jamaica
TT;Trindade e Tobago;S;trinidad
CB;Caraíbas;S;caribbean,caribe,caraibas,antilles,antilhas
AF;África;F;africa,african,afrique,africain
ZA;África do Sul;F;south africa,africa do sul
NG;Nigéria;F;nigeria,nollywood
GH;Gana;F;ghana
SN;Senegal;F;senegal
CI;Costa do Marfim;F;ivory coast,cote d ivoire,costa do marfim
CM;Camarões;F;cameroon,cameroun,camaroes
KE;Quénia;F;kenya,quenia
ET;Etiópia;F;ethiopia,etiopia
TZ;Tanzânia;F;tanzania
UG;Uganda;F;uganda
ZW;Zimbabué;F;zimbabwe
CD;Congo;F;congo,rdc
GN;Guiné;F;guinee,guinea conakry
ML;Mali;F;mali
SO;Somália;F;somalia
MA;Marrocos;M;morocco,maroc,marrocos
DZ;Argélia;M;algeria,algerie,argelia
TN;Tunísia;M;tunisia,tunisie
LY;Líbia;M;libya,libia
EG;Egito;M;egypt,egypte,egito,masr
SD;Sudão;M;sudan
AE;Emirados Árabes;M;uae,emirates,emirados,dubai
SA;Arábia Saudita;M;saudi,ksa,arabia saudita
QA;Catar;M;qatar,catar
KW;Kuwait;M;kuwait
BH;Barém;M;bahrain
OM;Omã;M;oman
YE;Iémen;M;yemen
JO;Jordânia;M;jordan
LB;Líbano;M;lebanon,liban
SY;Síria;M;syria
IQ;Iraque;M;iraq,irak,iraque
PS;Palestina;M;palestine,palestina
IL;Israel;M;israel
IR;Irão;M;iran,persian,farsi,irao
KU;Curdistão;M;kurdistan,kurdish,kurd
ARB;Mundo árabe;M;arab,arabic,arabe,arabia,osn,mbc
IN;Índia;A;india,indian,hindi,bollywood,tamil,telugu,punjabi,malayalam,bangla
PK;Paquistão;A;pakistan,urdu
BD;Bangladesh;A;bangladesh
AFG;Afeganistão;A;afghanistan,afghan
LK;Sri Lanka;A;sri lanka
NP;Nepal;A;nepal
CN;China;A;china,chinese,mandarin
HK;Hong Kong;A;hong kong
TW;Taiwan;A;taiwan
JP;Japão;A;japan,japanese,japao
KR;Coreia do Sul;A;korea,korean,coreia
TH;Tailândia;A;thailand,thai
VN;Vietname;A;vietnam,vietnamese,vietname
PH;Filipinas;A;philippines,filipino,pinoy,filipinas
MY;Malásia;A;malaysia,malasia
ID;Indonésia;A;indonesia
SG;Singapura;A;singapore
KZ;Cazaquistão;A;kazakhstan
UZ;Usbequistão;A;uzbekistan
AU;Austrália;O;australia,aussie
NZ;Nova Zelândia;O;new zealand
INT;Internacional;I;international,internacional,world,mundo,multi
`;

const codeAliases: Record<string, string> = {
  'UK': 'GB',
  'EN': 'GB',
  'USA': 'US',
  'AR': 'ARB',
  'ARA': 'ARB',
  'ARAB': 'ARB',
  'ARG': 'AR',
  'EXYU': 'YU',
  'EX-YU': 'YU',
  'LAT': 'LA',
  'LATAM': 'LA',
  'LATIN': 'LA',
  'LATINO': 'LA',
  'CARIB': 'CB',
  'AFR': 'AF',
  'NORDIC': 'NS',
  'SCAN': 'NS',
  'KUR': 'KU',
  'KURD': 'KU',
  'FA': 'IR',
  'IRN': 'IR',
  'PER': 'PE',
  'BRA': 'BR',
  'POR': 'PT',
  'PRT': 'PT',
  'CPV': 'CV',
  'ESP': 'ES',
  'FRA': 'FR',
  'GER': 'DE',
  'DEU': 'DE',
  'ITA': 'IT',
  'TUR': 'TR',
  'POL': 'PL',
  'ROU': 'RO',
  'RUS': 'RU',
  'IND': 'IN',
  'PAK': 'PK',
  'MEX': 'MX',
  'CAN': 'CA',
  'AUS': 'AU',
  'AGO': 'AO',
  'MOZ': 'MZ',
  'NGA': 'NG',
  'ZAF': 'ZA',
  'WW': 'INT',
};

const regionNames: Record<string, string> = {
  L: 'Lusófonos', E: 'Europa', N: 'América do Norte', S: 'América Latina e Caraíbas', F: 'África',
  M: 'Médio Oriente e mundo árabe', A: 'Ásia', O: 'Oceânia', I: 'Internacional',
};

const byCode = new Map<string, CategoryCountry>();
const byName: [string, CategoryCountry][] = [];

function load(): void {
  if (byCode.size) return;
  for (const line of table.trim().split('\n')) {
    const [code, name, region, synonyms] = line.split(';');
    const c = { code, name, region: regionNames[region] };
    byCode.set(code, c);
    for (const alias of synonyms.split(',')) byName.push([alias.trim(), c]);
  }
  byName.sort((a, b) => b[0].length - a[0].length);
}

function fromCode(raw: string): CategoryCountry | undefined {
  const code = raw.toUpperCase();
  const plain = code.replace(/-/g, '');
  return byCode.get(codeAliases[code] ?? code) ?? byCode.get(codeAliases[plain] ?? plain);
}

// "|PT| Desporto", "[BR] Filmes", "PT: Notícias", "UK ┃ Sport", "FR - Info", "(ES) Cine", "EX-YU | Sport".
const prefixRe = /^\s*[[(|┃▎•#]?\s*([A-Za-z]{2,4}(?:-[A-Za-z]{2})?)\s*[\])|:┃▎•★\-–/»>]/;
// "... (PT)", "... [BR]", "... | FR" no fim.
const suffixRe = /[[(|]\s*([A-Za-z]{2,4})\s*[\])]?\s*$/;

function flagCode(name: string): string | null {
  const cps = Array.from(name).map((c) => c.codePointAt(0) ?? 0);
  for (let i = 0; i + 1 < cps.length; i++) {
    const a = cps[i];
    const b = cps[i + 1];
    if (a >= 0x1f1e6 && a <= 0x1f1ff && b >= 0x1f1e6 && b <= 0x1f1ff) {
      return String.fromCharCode(a - 0x1f1e6 + 65, b - 0x1f1e6 + 65);
    }
  }
  return null;
}

export function countryByCode(code: string): CategoryCountry | undefined {
  load();
  return byCode.get(code.toUpperCase());
}

/** País de uma categoria: bandeira, código antes de um separador ou no fim, ou o nome do país. */
export function categoryCountry(name: string): CategoryCountry {
  load();
  const flag = flagCode(name);
  const fc = flag ? fromCode(flag) : undefined;
  if (fc) return fc;
  const p = prefixRe.exec(name);
  const pc = p ? fromCode(p[1]) : undefined;
  if (pc) return pc;
  const s = suffixRe.exec(name);
  const sc = s ? fromCode(s[1]) : undefined;
  if (sc) return sc;
  const words = ` ${normalizeForSearch(name)} `;
  for (const [alias, c] of byName) if (words.includes(` ${alias} `)) return c;
  return otherCountry;
}

/** Ordem dos países: por região (lusófonos primeiro e pela ordem da tabela), depois nome; "Outros" no fim. */
export function compareCountries(a: CategoryCountry, b: CategoryCountry): number {
  load();
  const ao = a.name === otherCountry.name ? 1 : 0;
  const bo = b.name === otherCountry.name ? 1 : 0;
  if (ao || bo) return ao - bo;
  const ra = categoryRegions.indexOf(a.region);
  const rb = categoryRegions.indexOf(b.region);
  if (ra !== rb) return ra - rb;
  if (a.region === 'Lusófonos') {
    const order = Array.from(byCode.values()).filter((c) => c.region === 'Lusófonos');
    return order.findIndex((c) => c.code === a.code) - order.findIndex((c) => c.code === b.code);
  }
  return normalizeForSearch(a.name) < normalizeForSearch(b.name) ? -1 : normalizeForSearch(a.name) > normalizeForSearch(b.name) ? 1 : 0;
}

/** "|PT| Desporto" → "Desporto". */
export function cleanCategoryName(name: string): string {
  const p = prefixRe.exec(name);
  if (p && fromCode(p[1])) {
    const rest = name.slice(p.index + p[0].length).replace(/^[\s|:┃▎•★\-–/»>\])]+/, '');
    if (rest.trim()) return rest.trim();
  }
  return name.trim();
}

export type CategoryGenre =
  | 'sports' | 'news' | 'kids' | 'movies' | 'series' | 'documentary' | 'music'
  | 'religion' | 'uhd' | 'events' | 'general' | 'adult' | 'other';

export const genreLabels: Record<CategoryGenre, string> = {
  sports: 'Desporto', news: 'Notícias', kids: 'Infantil', movies: 'Filmes', series: 'Séries e novelas',
  documentary: 'Documentários', music: 'Música', religion: 'Religião', uhd: '4K / UHD', events: 'PPV e eventos',
  general: 'Generalistas', adult: 'Adultos', other: 'Outros',
};

export const genreOrder = Object.keys(genreLabels) as CategoryGenre[];

const genreWords: [CategoryGenre, RegExp][] = [
  ['adult', /\b(xxx|adult|adulto|adultos|porn\w*|erotic\w*)\b/],
  ['kids', /\b(kids?|infantil|infantis|crianca|criancas|cartoons?|desenhos?|junior|disney|nick|nickelodeon|baby|enfants?|ninos|anime)\b/],
  ['sports', /\b(sports?|desporto|desportos|esportes?|deportes?|futebol|football|soccer|futbol|nba|nfl|nhl|mlb|ufc|f1|formula|liga|premier|laliga|bundesliga|serie a|ligue 1|champions|dazn|eleven|eurosport|bein|espn|sky sports?|golf|tennis|tenis|boxing|boxe|wwe|racing|moto ?gp|nascar|cricket|rugby|sport tv|btsport|tnt sports?)\b/],
  ['news', /\b(news|noticias|noticia|info|informacao|jornal|cnn|bbc news|actualites|nachrichten)\b/],
  ['documentary', /\b(docu\w*|documentar\w*|discovery|nat ?geo|national geographic|history|historia|natureza|nature|animal planet|science|ciencia)\b/],
  ['music', /\b(music|musica|musique|musik|mtv|hits|clips?|karaoke)\b/],
  ['religion', /\b(relig\w*|gospel|igreja|church|islam\w*|quran|coran|christian|catolic\w*|evangel\w*|bible|biblia)\b/],
  ['uhd', /\b(4k|uhd|8k|hevc)\b/],
  ['events', /\b(ppv|events?|eventos?|24 7|live events?)\b/],
  ['movies', /\b(movies?|filmes?|films?|cinema|cine|peliculas?|vod|box ?office)\b/],
  ['series', /\b(series?|novelas?|telenovelas?|doramas?|sitcoms?|shows?)\b/],
  ['general', /\b(general|generalistas?|generalist|nacionais|nacional|national|entertainment|entretenimento|variedades|variety|abertos?|local|regional|canais|channels|tv)\b/],
];

/** Tipo de conteúdo pelo nome da categoria ("|PT| Desporto" → Desporto). */
export function categoryGenre(name: string): CategoryGenre {
  if (looksAdult(name)) return 'adult';
  const words = normalizeForSearch(name);
  for (const [g, re] of genreWords) if (re.test(words)) return g;
  return 'other';
}
