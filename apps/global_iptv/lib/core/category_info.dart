import 'parental.dart';
import 'search.dart';

/// País (ou zona) de uma categoria do fornecedor.
class CategoryCountry {
  const CategoryCountry(this.code, this.name, this.region);

  /// Código curto para o selo (ex.: "PT", "AR" para mundo árabe).
  final String code;
  final String name;
  final String region;
}

/// Regiões pela ordem da barra lateral (lusófonos primeiro: público de CV).
const categoryRegions = [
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

const otherCountry = CategoryCountry('', 'Outros', 'Internacional');

// Código;Nome;Região;sinónimos (nomes em PT/EN/FR/ES, sem acentos).
// Lusófonos: L, Europa: E, América do Norte: N, América Latina: S,
// África: F, Médio Oriente: M, Ásia: A, Oceânia: O, Internacional: I.
const _table = '''
CV;Cabo Verde;L;cabo verde,cape verde,cap vert,caboverde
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
''';

/// Códigos usados nos painéis que não são o ISO do país (ou que nos
/// painéis querem dizer outra coisa: "AR" é quase sempre árabe).
const _codeAliases = {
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

const _regionNames = {
  'L': 'Lusófonos',
  'E': 'Europa',
  'N': 'América do Norte',
  'S': 'América Latina e Caraíbas',
  'F': 'África',
  'M': 'Médio Oriente e mundo árabe',
  'A': 'Ásia',
  'O': 'Oceânia',
  'I': 'Internacional',
};

final Map<String, CategoryCountry> _byCode = {};
final List<(String, CategoryCountry)> _byName = [];

void _loadTable() {
  if (_byCode.isNotEmpty) return;
  for (final line in _table.trim().split('\n')) {
    final parts = line.split(';');
    final country = CategoryCountry(
      parts[0],
      parts[1],
      _regionNames[parts[2]]!,
    );
    _byCode[parts[0]] = country;
    for (final alias in parts[3].split(',')) {
      _byName.add((alias.trim(), country));
    }
  }
  // Nomes mais compridos primeiro ("south africa" antes de "africa").
  _byName.sort((a, b) => b.$1.length.compareTo(a.$1.length));
}

/// Todos os países/zonas conhecidos, por região (lusófonos primeiro) e nome.
List<CategoryCountry> allCountries() {
  _loadTable();
  final list = _byCode.values.toList()
    ..sort((a, b) {
      final r = categoryRegions
          .indexOf(a.region)
          .compareTo(categoryRegions.indexOf(b.region));
      return r != 0 ? r : a.name.compareTo(b.name);
    });
  return list;
}

/// País/zona pelo código ("PT", "BR"...), ou null.
CategoryCountry? countryByCode(String code) {
  _loadTable();
  return _byCode[code.toUpperCase()];
}

CategoryCountry? _fromCode(String raw) {
  final code = raw.toUpperCase();
  return _byCode[_codeAliases[code] ?? code] ??
      _byCode[_codeAliases[code.replaceAll('-', '')] ??
          code.replaceAll('-', '')];
}

// "|PT| Desporto", "[BR] Filmes", "PT: Notícias", "UK ┃ Sport", "FR - Info",
// "(ES) Cine", "EX-YU | Sport", "PT★ ..." — o código vem antes de um separador.
final _prefix = RegExp(
  r'^\s*[\[\(|┃▎•#]?\s*([A-Za-z]{2,4}(?:-[A-Za-z]{2})?)\s*[\]\)|:┃▎•★\-–/»>]',
);
// "... (PT)", "... [BR]", "... | FR" no fim.
final _suffix = RegExp(r'[\[\(|]\s*([A-Za-z]{2,4})\s*[\]\)]?\s*$');

/// Bandeira em emoji (dois indicadores regionais) → código ISO.
String? _flagCode(String name) {
  final runes = name.runes.toList();
  for (var i = 0; i + 1 < runes.length; i++) {
    final a = runes[i], b = runes[i + 1];
    if (a >= 0x1F1E6 && a <= 0x1F1FF && b >= 0x1F1E6 && b <= 0x1F1FF) {
      return String.fromCharCodes([a - 0x1F1E6 + 65, b - 0x1F1E6 + 65]);
    }
  }
  return null;
}

/// País de uma categoria: bandeira, código antes de um separador ("|PT|",
/// "BR:", "UK ┃") ou no fim ("(FR)"), ou o nome do país em qualquer sítio
/// ("Desporto Portugal", "FRANCE SPORTS"). Sem nada disto: "Outros".
CategoryCountry categoryCountry(String name) {
  _loadTable();
  final flag = _flagCode(name);
  if (flag != null) {
    final c = _fromCode(flag);
    if (c != null) return c;
  }
  final prefix = _prefix.firstMatch(name);
  if (prefix != null) {
    final c = _fromCode(prefix.group(1)!);
    if (c != null) return c;
  }
  final suffix = _suffix.firstMatch(name);
  if (suffix != null) {
    final c = _fromCode(suffix.group(1)!);
    if (c != null) return c;
  }
  final words = ' ${normalizeForSearch(name)} ';
  for (final (alias, country) in _byName) {
    if (words.contains(' $alias ')) return country;
  }
  return otherCountry;
}

/// Nome do país da categoria (compatível com a versão antiga).
String countryForCategory(String name) => categoryCountry(name).name;

/// Código do país do utilizador ("CV"); os seus canais aparecem primeiro.
String preferredCountry = '';

/// Ordem dos países na barra lateral: por região (lusófonos primeiro),
/// depois alfabética; "Outros" no fim.
int compareCountries(String a, String b) {
  _loadTable();
  CategoryCountry find(String n) => n == otherCountry.name
      ? otherCountry
      : _byCode.values.firstWhere(
          (c) => c.name == n,
          orElse: () => otherCountry,
        );
  final ca = find(a), cb = find(b);
  // O país do utilizador (localização/fuso horário) vem sempre primeiro.
  if (preferredCountry.isNotEmpty && ca.code != cb.code) {
    if (ca.code == preferredCountry) return -1;
    if (cb.code == preferredCountry) return 1;
  }
  if (ca.name == otherCountry.name || cb.name == otherCountry.name) {
    return (ca.name == otherCountry.name ? 1 : 0) -
        (cb.name == otherCountry.name ? 1 : 0);
  }
  final ra = categoryRegions.indexOf(ca.region);
  final rb = categoryRegions.indexOf(cb.region);
  if (ra != rb) return ra.compareTo(rb);
  if (ca.region == 'Lusófonos') {
    // Ordem fixa: CV, PT, BR, AO, MZ...
    final order = _byCode.values.where((c) => c.region == 'Lusófonos').toList();
    return order.indexOf(ca).compareTo(order.indexOf(cb));
  }
  return normalizeForSearch(ca.name).compareTo(normalizeForSearch(cb.name));
}

/// País do nome (para mostrar o selo e a região).
CategoryCountry countryNamed(String name) {
  _loadTable();
  return _byCode.values.firstWhere(
    (c) => c.name == name,
    orElse: () => otherCountry,
  );
}

/// Nome da categoria sem o código do país ("|PT| Desporto" → "Desporto").
String cleanCategoryName(String name) {
  final prefix = _prefix.firstMatch(name);
  if (prefix != null && _fromCode(prefix.group(1)!) != null) {
    final rest = name
        .substring(prefix.end)
        .replaceFirst(RegExp(r'^[\s|:┃▎•★\-–/»>\]\)]+'), '');
    if (rest.trim().isNotEmpty) return rest.trim();
  }
  return name.trim();
}

/// Tipo de conteúdo de uma categoria.
enum CategoryGenre {
  sports('Desporto'),
  news('Notícias'),
  kids('Infantil'),
  movies('Filmes'),
  series('Séries e novelas'),
  documentary('Documentários'),
  music('Música'),
  religion('Religião'),
  uhd('4K / UHD'),
  events('PPV e eventos'),
  general('Generalistas'),
  adult('Adultos'),
  other('Outros');

  const CategoryGenre(this.label);
  final String label;
}

final _genreWords = <CategoryGenre, RegExp>{
  CategoryGenre.adult: RegExp(
    r'\b(xxx|adult|adulto|adultos|porn\w*|erotic\w*)\b',
  ),
  CategoryGenre.kids: RegExp(
    r'\b(kids?|infantil|infantis|crianca|criancas|cartoons?|desenhos?|'
    r'junior|disney|nick|nickelodeon|baby|enfants?|ninos|anime)\b',
  ),
  CategoryGenre.sports: RegExp(
    r'\b(sports?|desporto|desportos|esportes?|deportes?|futebol|football|'
    r'soccer|futbol|nba|nfl|nhl|mlb|ufc|f1|formula|liga|premier|laliga|'
    r'bundesliga|serie a|ligue 1|champions|dazn|eleven|eurosport|bein|'
    r'espn|sky sports?|golf|tennis|tenis|boxing|boxe|wwe|racing|moto ?gp|'
    r'nascar|cricket|rugby|sport tv|btsport|tnt sports?)\b',
  ),
  CategoryGenre.news: RegExp(
    r'\b(news|noticias|noticia|info|informacao|jornal|cnn|bbc news|'
    r'actualites|nachrichten)\b',
  ),
  CategoryGenre.documentary: RegExp(
    r'\b(docu\w*|documentar\w*|discovery|nat ?geo|national geographic|'
    r'history|historia|natureza|nature|animal planet|science|ciencia)\b',
  ),
  CategoryGenre.music: RegExp(
    r'\b(music|musica|musique|musik|mtv|hits|clips?|karaoke)\b',
  ),
  CategoryGenre.religion: RegExp(
    r'\b(relig\w*|gospel|igreja|church|islam\w*|quran|coran|christian|'
    r'catolic\w*|evangel\w*|bible|biblia)\b',
  ),
  CategoryGenre.uhd: RegExp(r'\b(4k|uhd|8k|hevc)\b'),
  CategoryGenre.events: RegExp(r'\b(ppv|events?|eventos?|24 7|live events?)\b'),
  CategoryGenre.movies: RegExp(
    r'\b(movies?|filmes?|films?|cinema|cine|peliculas?|vod|box ?office)\b',
  ),
  CategoryGenre.series: RegExp(
    r'\b(series?|novelas?|telenovelas?|doramas?|sitcoms?|shows?)\b',
  ),
  CategoryGenre.general: RegExp(
    r'\b(general|generalistas?|generalist|nacionais|nacional|national|'
    r'entertainment|entretenimento|variedades|variety|abertos?|local|'
    r'regional|canais|channels|tv)\b',
  ),
};

/// Tipo de conteúdo pelo nome da categoria ("|PT| Desporto" → Desporto).
CategoryGenre categoryGenre(String name) {
  if (looksAdult(name)) return CategoryGenre.adult;
  final words = normalizeForSearch(name);
  for (final entry in _genreWords.entries) {
    if (entry.value.hasMatch(words)) return entry.key;
  }
  return CategoryGenre.other;
}
