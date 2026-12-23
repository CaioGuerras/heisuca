import '../../media/media_file_info.dart';
import '../../media/media_item.dart';
import '../../media/media_version.dart';
import '../../utils/language_codes.dart';
import '../../utils/resolution_label.dart';

/// O que a ficha da TV diz do arquivo: a linha curta, ao lado do botão, e as linhas do painel "Detalhes".
///
/// Só texto pronto, sem tela e sem servidor. Nome e caminho do arquivo nunca aparecem aqui.

const _naoInformado = 'Não informado';

List<MediaStreamDetails> _faixas(MediaFileVersion? arquivo, MediaStreamKind tipo) => [
  for (final parte in arquivo?.parts ?? const <MediaFilePart>[])
    for (final faixa in parte.streams)
      if (faixa.kind == tipo) faixa,
];

String? _codigoDoIdioma(MediaStreamDetails faixa) {
  final codigo = (faixa.languageCode ?? faixa.language)?.trim();
  return codigo == null || codigo.isEmpty || codigo.toLowerCase() == 'und' ? null : codigo;
}

bool _emPortugues(MediaStreamDetails faixa) {
  final codigo = _codigoDoIdioma(faixa)?.toLowerCase();
  return codigo != null && (codigo == 'por' || codigo == 'pob' || codigo.split(RegExp('[-_]')).first == 'pt');
}

String _idioma(MediaStreamDetails faixa) {
  final codigo = _codigoDoIdioma(faixa);
  if (codigo == null) return 'Idioma não informado';
  final nome = LanguageCodes.getDisplayName(codigo);
  return nome.isEmpty ? codigo : nome;
}

String _canais(int? canais) => switch (canais) {
  null || <= 0 => '',
  6 => '5.1',
  8 => '7.1',
  _ => '$canais.0',
};

String _resolucao(MediaFileVersion arquivo, MediaStreamDetails? video) {
  final rotulo =
      resolutionLabelFromDimensions(video?.width ?? arquivo.width, video?.height ?? arquivo.height) ??
      arquivo.videoResolutionLabel;
  return rotulo == null || rotulo.trim().isEmpty ? '' : resolutionDisplayLabel(rotulo);
}

String _codec(String? codec) => switch (codec?.toLowerCase()) {
  null || '' => '',
  'h264' || 'avc' || 'avc1' => 'H.264',
  'hevc' || 'h265' || 'hvc1' || 'hev1' => 'H.265',
  final outro => outro.toUpperCase(),
};

String _faixaDeCor(MediaVideoRange? faixa) => switch (faixa) {
  MediaVideoRange.dolbyVision || MediaVideoRange.dolbyVisionHdr10 || MediaVideoRange.dolbyVisionHlg => 'Dolby Vision',
  MediaVideoRange.hdr || MediaVideoRange.hdr10 || MediaVideoRange.hdr10Plus || MediaVideoRange.hlg => 'HDR',
  _ => '',
};

String? _semVazios(Iterable<String> partes, [String separador = ' · ']) {
  final texto = partes.where((parte) => parte.isNotEmpty).join(separador);
  return texto.isEmpty ? null : texto;
}

/// "4K · Dolby Vision · Atmos · Dublado · Legendado": só o que ajuda a escolher. Sem nada a dizer, `null`.
String? linhaCurtaDe(MediaFileVersion? arquivo) {
  if (arquivo == null) return null;
  final video = _faixas(arquivo, MediaStreamKind.video).firstOrNull;
  final audios = _faixas(arquivo, MediaStreamKind.audio);
  final canais = audios.fold(0, (maior, a) => (a.channels ?? 0) > maior ? a.channels! : maior);
  final atmos = audios.any((a) => '${a.title} ${a.displayTitle} ${a.profile}'.toLowerCase().contains('atmos'));
  return _semVazios([
    if (_resolucao(arquivo, video) == '4K') '4K',
    _faixaDeCor(video?.videoRange),
    if (atmos) 'Atmos' else if (canais >= 8) '7.1' else if (canais >= 6) '5.1',
    if (audios.any(_emPortugues)) 'Dublado',
    if (_faixas(arquivo, MediaStreamKind.subtitle).isNotEmpty) 'Legendado',
  ]);
}

String? _legendas(List<MediaStreamDetails> faixas) {
  final idiomas = faixas.map(_idioma).toSet();
  if (idiomas.isEmpty) return null;
  final portugues = faixas.where(_emPortugues).map(_idioma).firstOrNull;
  if (portugues == null) return idiomas.join(', ');
  return idiomas.length == 1 ? portugues : '$portugues e mais ${idiomas.length - 1}';
}

String? _tamanho(int bytes) =>
    bytes <= 0 ? null : '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} GB';

/// As linhas do painel "Detalhes". Sem [arquivo] (os dados ainda não chegaram), ficam só as da obra.
List<(String, String)> fichaTecnicaDe(MediaItem obra, MediaFileVersion? arquivo) {
  String juntos(List<String>? nomes) => (nomes ?? const []).map((n) => n.trim()).where((n) => n.isNotEmpty).join(', ');
  final linhas = <(String, String?)>[
    ('Direção', juntos(obra.directors)),
    ('Gêneros', juntos(obra.genres)),
    ('Estúdio', obra.studio?.trim()),
  ];
  if (arquivo != null) {
    final video = _faixas(arquivo, MediaStreamKind.video).firstOrNull;
    final audios = _faixas(arquivo, MediaStreamKind.audio);
    final legendas = _faixas(arquivo, MediaStreamKind.subtitle);
    // Sem nenhuma faixa, o servidor não descreveu o arquivo: não dá para dizer que ele não tem legenda.
    final descrito = video != null || audios.isNotEmpty || legendas.isNotEmpty;
    linhas.addAll([
      (
        'Vídeo',
        _semVazios([
          _resolucao(arquivo, video),
          _codec(video?.codec ?? arquivo.videoCodec),
          video?.videoRange.label ?? '',
        ]),
      ),
      (
        'Áudio',
        _semVazios({
          for (final a in audios) [_idioma(a), _canais(a.channels)].where((p) => p.isNotEmpty).join(' '),
        }, ', '),
      ),
      ('Legendas', legendas.isEmpty && descrito ? 'Não tem' : _legendas(legendas)),
      ('Tamanho', _tamanho(arquivo.totalFileSize)),
    ]);
  }
  return [for (final (nome, valor) in linhas) (nome, valor == null || valor.isEmpty ? _naoInformado : valor)];
}

/// O arquivo que corresponde à versão [indice] de [versoes].
///
/// As duas listas vêm de pedidos diferentes: casa pelo id; sem id, pela posição, se elas têm o mesmo tamanho.
MediaFileVersion? arquivoDaVersao(MediaFileInfo? info, List<MediaVersion> versoes, int indice) {
  final arquivos = info?.versions ?? const <MediaFileVersion>[];
  if (arquivos.isEmpty) return null;
  if (indice < 0 || indice >= versoes.length) return arquivos.first;
  final id = versoes[indice].id;
  final mesmo = id.isEmpty ? null : arquivos.where((arquivo) => arquivo.id == id).firstOrNull;
  return mesmo ?? (arquivos.length == versoes.length ? arquivos[indice] : arquivos.first);
}
