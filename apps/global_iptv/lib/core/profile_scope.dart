/// Perfil ativo. O perfil principal ("default") usa as chaves antigas, para
/// quem já tinha favoritos e "Continuar a ver" não perder nada.
String activeProfileId = 'default';

/// Perfil Crianças ativo: só categorias infantis.
bool kidsProfileActive = false;

/// Chave de armazenamento do perfil ativo.
String scopedKey(String base) =>
    activeProfileId == 'default' ? base : '$base@$activeProfileId';

final _kidsWords = RegExp(
  r'infant|kids?\b|crian|desenho|anima|cartoon|disney|pixar|junior|'
  r'baby|bebé|bebe|nick|famil|escola|educa',
  caseSensitive: false,
);

/// Categoria própria para o perfil Crianças (pelo nome).
bool looksForKids(String groupName) => _kidsWords.hasMatch(groupName);

/// Modo anónimo (até fechar a app): nada do que se vê fica em "Vistos
/// recentemente" nem em "Continuar a ver".
bool privateMode = false;

/// Endereços de conteúdo sensível (grupos adultos ou bloqueados pelo PIN):
/// nunca ficam no histórico, mesmo fora do modo anónimo.
final privateStreams = <String>{};

/// Este endereço não deve ficar no histórico?
bool isPrivateUrl(Uri url) =>
    privateMode || privateStreams.contains(url.toString());
