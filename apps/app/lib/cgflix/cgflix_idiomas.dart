// Nomes de idioma em português (refino 2b): "Português", "Inglês", "Japonês" no lugar de
// "Portuguese/English/Japanese" que vinham da tabela ISO do upstream (em inglês). Vale em todas as
// listas e resumos (Áudio e legenda, faixas do player, busca de legendas) quando o app está em
// português. Gancho de uma linha em `lib/utils/language_codes.dart`.
import '../data/iso_639_data.dart';
import '../i18n/strings.g.dart';

/// O app está em português? (os outros idiomas continuam com os nomes do upstream)
bool get cgflixPortugueseNames => LocaleSettings.currentLocale == AppLocale.pt;

/// Nome em português do idioma ISO 639-1 [code1], com inicial maiúscula.
String? cgflixLanguageNamePt(String code1) => _nomes[code1];

/// Países que aparecem nos códigos de região ("pt-BR" → "Português (Brasil)").
const cgflixRegionNamesPt = <String, String>{
  'AU': 'Austrália',
  'BR': 'Brasil',
  'CA': 'Canadá',
  'GB': 'Reino Unido',
  'HK': 'Hong Kong',
  'MX': 'México',
  'PT': 'Portugal',
  'TW': 'Taiwan',
  'US': 'Estados Unidos',
  'ES': 'Espanha',
  'FR': 'França',
  '419': 'América Latina',
};

/// O que o título de uma faixa diz além do nome do arquivo: idioma (ISO 639-1), região e marcas.
typedef TituloDeFaixaPt = ({String? idioma, String? regiao, List<String> marcas});

/// Lê o título de faixa que veio em inglês no arquivo ("Latin America", "Portuguese (Brazil)",
/// "English [SDH]"). Só responde quando reconhece o título inteiro: texto escrito por alguém
/// ("Tradução do grupo X") devolve null e aparece como está.
TituloDeFaixaPt? cgflixLerTituloDeFaixa(String titulo) {
  final palavras = titulo
      .toLowerCase()
      .split(RegExp(r'[\s()\[\]_,/&\-–]+'))
      .where((p) => p.isNotEmpty && p != 'and')
      .toList();
  if (palavras.isEmpty) return null;

  String? idioma;
  String? regiao;
  var europeu = false;
  final marcas = <String>[];
  var i = 0;
  while (i < palavras.length) {
    final duas = i + 1 < palavras.length ? '${palavras[i]} ${palavras[i + 1]}' : null;
    final trecho = duas != null && _termosDeTitulo.containsKey(duas) ? duas : palavras[i];
    final termo = _termosDeTitulo[trecho];
    if (termo != null) {
      idioma ??= termo.idioma;
      regiao ??= termo.regiao;
      if (termo.marca != null && !marcas.contains(termo.marca)) marcas.add(termo.marca!);
      europeu = europeu || trecho == 'european';
    } else {
      final codigo = _codigoPeloNomeEmIngles[trecho];
      if (codigo == null) return null;
      idioma = codigo;
    }
    i += trecho == duas ? 2 : 1;
  }
  if (europeu) regiao ??= const {'pt': 'PT', 'es': 'ES', 'fr': 'FR'}[idioma];
  return (idioma: idioma, regiao: cgflixRegionNamesPt[regiao] ?? regiao, marcas: marcas);
}

final _codigoPeloNomeEmIngles = {for (final l in languageEntries.values) l.name.toLowerCase(): l.code1};

const _termosDeTitulo = <String, ({String? idioma, String? regiao, String? marca})>{
  'latin america': (idioma: null, regiao: '419', marca: null),
  'latin american': (idioma: null, regiao: '419', marca: null),
  'latin': (idioma: null, regiao: '419', marca: null),
  'latino': (idioma: null, regiao: '419', marca: null),
  'latam': (idioma: null, regiao: '419', marca: null),
  'brazil': (idioma: null, regiao: 'BR', marca: null),
  'brazilian': (idioma: 'pt', regiao: 'BR', marca: null),
  'european': (idioma: null, regiao: null, marca: null),
  'portugal': (idioma: null, regiao: 'PT', marca: null),
  'spain': (idioma: null, regiao: 'ES', marca: null),
  'castilian': (idioma: 'es', regiao: 'ES', marca: null),
  'mexico': (idioma: null, regiao: 'MX', marca: null),
  'mexican': (idioma: null, regiao: 'MX', marca: null),
  'canada': (idioma: null, regiao: 'CA', marca: null),
  'canadian': (idioma: null, regiao: 'CA', marca: null),
  'france': (idioma: null, regiao: 'FR', marca: null),
  'united states': (idioma: null, regiao: 'US', marca: null),
  'united kingdom': (idioma: null, regiao: 'GB', marca: null),
  'australia': (idioma: null, regiao: 'AU', marca: null),
  'hong kong': (idioma: null, regiao: 'HK', marca: null),
  'taiwan': (idioma: null, regiao: 'TW', marca: null),
  'simplified': (idioma: 'zh', regiao: 'Simplificado', marca: null),
  'traditional': (idioma: 'zh', regiao: 'Tradicional', marca: null),
  'sdh': (idioma: null, regiao: null, marca: 'Para surdos (SDH)'),
  'cc': (idioma: null, regiao: null, marca: 'Para surdos (SDH)'),
  'closed captions': (idioma: null, regiao: null, marca: 'Para surdos (SDH)'),
  'hearing impaired': (idioma: null, regiao: null, marca: 'Para surdos (SDH)'),
  'commentary': (idioma: null, regiao: null, marca: 'Comentários'),
  'signs songs': (idioma: null, regiao: null, marca: 'Placas e músicas'),
  'full': (idioma: null, regiao: null, marca: 'Completa'),
  'forced': (idioma: null, regiao: null, marca: null), // a faixa já diz "(forçada)"
};

/// Ordem alfabética sem tropeçar nos acentos ("Árabe" junto do "A").
String cgflixSortKey(String name) {
  const de = 'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇáàâãäéèêëíìîïóòôõöúùûüç';
  const para = 'AAAAAEEEEIIIIOOOOOUUUUCaaaaaeeeeiiiiooooouuuuc';
  final out = StringBuffer();
  for (final ch in name.split('')) {
    final i = de.indexOf(ch);
    out.write(i < 0 ? ch : para[i]);
  }
  return out.toString().toLowerCase();
}

const _nomes = <String, String>{
  'aa': 'Afar',
  'ab': 'Abecásio',
  'ae': 'Avéstico',
  'af': 'Africâner',
  'ak': 'Akan',
  'am': 'Amárico',
  'an': 'Aragonês',
  'ar': 'Árabe',
  'as': 'Assamês',
  'av': 'Avárico',
  'ay': 'Aimará',
  'az': 'Azerbaijano',
  'ba': 'Bashkir',
  'be': 'Bielorrusso',
  'bg': 'Búlgaro',
  'bh': 'Biari',
  'bi': 'Bislamá',
  'bm': 'Bambara',
  'bn': 'Bengali',
  'bo': 'Tibetano',
  'br': 'Bretão',
  'bs': 'Bósnio',
  'ca': 'Catalão',
  'ce': 'Checheno',
  'ch': 'Chamorro',
  'co': 'Corso',
  'cr': 'Cree',
  'cs': 'Tcheco',
  'cu': 'Eslavo eclesiástico',
  'cv': 'Chuvache',
  'cy': 'Galês',
  'da': 'Dinamarquês',
  'de': 'Alemão',
  'dv': 'Divehi',
  'dz': 'Butanês',
  'ee': 'Jeje',
  'el': 'Grego',
  'en': 'Inglês',
  'eo': 'Esperanto',
  'es': 'Espanhol',
  'et': 'Estoniano',
  'eu': 'Basco',
  'fa': 'Persa',
  'ff': 'Fula',
  'fi': 'Finlandês',
  'fj': 'Fijiano',
  'fo': 'Feroês',
  'fr': 'Francês',
  'fy': 'Frísio ocidental',
  'ga': 'Irlandês',
  'gd': 'Gaélico escocês',
  'gl': 'Galego',
  'gn': 'Guarani',
  'gu': 'Guzerate',
  'gv': 'Manx',
  'ha': 'Hauçá',
  'he': 'Hebraico',
  'hi': 'Hindi',
  'ho': 'Hiri motu',
  'hr': 'Croata',
  'ht': 'Haitiano',
  'hu': 'Húngaro',
  'hy': 'Armênio',
  'hz': 'Herero',
  'ia': 'Interlíngua',
  'id': 'Indonésio',
  'ie': 'Interlingue',
  'ig': 'Igbo',
  'ii': 'Yi de Sichuan',
  'ik': 'Inupiaque',
  'io': 'Ido',
  'is': 'Islandês',
  'it': 'Italiano',
  'iu': 'Inuktitut',
  'ja': 'Japonês',
  'jv': 'Javanês',
  'ka': 'Georgiano',
  'kg': 'Congolês',
  'ki': 'Quicuio',
  'kj': 'Cuanhama',
  'kk': 'Cazaque',
  'kl': 'Groenlandês',
  'km': 'Khmer',
  'kn': 'Canarês',
  'ko': 'Coreano',
  'kr': 'Canúri',
  'ks': 'Caxemira',
  'ku': 'Curdo',
  'kv': 'Komi',
  'kw': 'Córnico',
  'ky': 'Quirguiz',
  'la': 'Latim',
  'lb': 'Luxemburguês',
  'lg': 'Luganda',
  'li': 'Limburguês',
  'ln': 'Lingala',
  'lo': 'Laosiano',
  'lt': 'Lituano',
  'lu': 'Luba-catanga',
  'lv': 'Letão',
  'mg': 'Malgaxe',
  'mh': 'Marshalês',
  'mi': 'Maori',
  'mk': 'Macedônio',
  'ml': 'Malaiala',
  'mn': 'Mongol',
  'mr': 'Marati',
  'ms': 'Malaio',
  'mt': 'Maltês',
  'my': 'Birmanês',
  'na': 'Nauruano',
  'nb': 'Norueguês bokmål',
  'nd': 'Ndebele do norte',
  'ne': 'Nepalês',
  'ng': 'Dongo',
  'nl': 'Holandês',
  'nn': 'Norueguês nynorsk',
  'no': 'Norueguês',
  'nr': 'Ndebele do sul',
  'nv': 'Navajo',
  'ny': 'Nianja',
  'oc': 'Occitânico',
  'oj': 'Ojibwa',
  'om': 'Oromo',
  'or': 'Oriá',
  'os': 'Osseto',
  'pa': 'Panjabi',
  'pi': 'Páli',
  'pl': 'Polonês',
  'ps': 'Pashto',
  'pt': 'Português',
  'qu': 'Quíchua',
  'rm': 'Romanche',
  'rn': 'Kirundi',
  'ro': 'Romeno',
  'ru': 'Russo',
  'rw': 'Quiniaruanda',
  'sa': 'Sânscrito',
  'sc': 'Sardo',
  'sd': 'Sindi',
  'se': 'Sámi do norte',
  'sg': 'Sango',
  'si': 'Cingalês',
  'sk': 'Eslovaco',
  'sl': 'Esloveno',
  'sm': 'Samoano',
  'sn': 'Xona',
  'so': 'Somali',
  'sq': 'Albanês',
  'sr': 'Sérvio',
  'ss': 'Suázi',
  'st': 'Soto do sul',
  'su': 'Sundanês',
  'sv': 'Sueco',
  'sw': 'Suaíli',
  'ta': 'Tâmil',
  'te': 'Télugo',
  'tg': 'Tadjique',
  'th': 'Tailandês',
  'ti': 'Tigrínia',
  'tk': 'Turcomeno',
  'tl': 'Tagalo',
  'tn': 'Tswana',
  'to': 'Tonganês',
  'tr': 'Turco',
  'ts': 'Tsonga',
  'tt': 'Tártaro',
  'tw': 'Twi',
  'ty': 'Taitiano',
  'ug': 'Uigur',
  'uk': 'Ucraniano',
  'ur': 'Urdu',
  'uz': 'Uzbeque',
  've': 'Venda',
  'vi': 'Vietnamita',
  'vo': 'Volapuque',
  'wa': 'Valão',
  'wo': 'Uolofe',
  'xh': 'Xhosa',
  'yi': 'Iídiche',
  'yo': 'Iorubá',
  'za': 'Zhuang',
  'zh': 'Chinês',
  'zu': 'Zulu',
};

/// Os idiomas que o CGFLIX mais usa vêm primeiro nas listas (o resto segue em ordem alfabética).
const cgflixCommonLanguages = ['pt', 'en', 'ja', 'es'];

/// [items] com os idiomas de [cgflixCommonLanguages] no topo, na ordem dela.
List<T> cgflixCommonLanguagesFirst<T>(List<T> items, String Function(T) code1) => [
  for (final c in cgflixCommonLanguages) ...items.where((i) => code1(i) == c),
  ...items.where((i) => !cgflixCommonLanguages.contains(code1(i))),
];

/// Áudio sem idioma escolhido: o servidor toca a faixa padrão do arquivo, que é a original.
const cgflixOriginalAudioLabel = 'Original do título';
