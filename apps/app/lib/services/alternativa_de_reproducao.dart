import 'dart:math';

import '../media/media_version.dart';
import '../models/transcode_quality_preset.dart';
import '../utils/resolution_label.dart';
import 'media_source_ranker.dart';

/// Para onde trocar quando a versão atual não toca bem: outro arquivo ([indiceDaVersao]) ou o mesmo arquivo
/// convertido pelo servidor ([qualidade]). O [rotulo] já vem pronto para a tela ("1080p", "4K").
typedef AlternativaDeReproducao = ({int? indiceDaVersao, TranscodeQualityPreset? qualidade, String rotulo});

/// Degraus pedidos ao servidor, do maior para o menor.
const _degraus = [TranscodeQualityPreset.p720_3mbps, TranscodeQualityPreset.p480_1_5mbps];

/// O vídeo chega devagar: a melhor opção que pesa **menos** do que toca agora, ou `null`.
///
/// Primeiro outra versão já pronta e menor; depois a conversão, se o servidor converte; por último a mesma altura em
/// outro codec, que ajuda quando o lento é o aparelho.
AlternativaDeReproducao? alternativaMaisLeve({
  required List<MediaVersion> versoes,
  required MediaVersion? atual,
  required TranscodeQualityPreset qualidadeAtual,
  required bool servidorConverte,
}) {
  final altura = _menor(_altura(atual), qualidadeAtual.resolutionHeight);
  final kbps = _menor(atual?.bitrate, qualidadeAtual.videoBitrateKbps);

  ({int indice, int altura})? menor;
  for (final (indice, versao) in versoes.indexed) {
    final alturaDela = _altura(versao);
    if (altura == null || alturaDela == null || alturaDela >= altura) continue;
    if (versao.id == atual?.id || _pesaMais(versao, kbps) || !isVersionPlayable(versao)) continue;
    if (menor == null || alturaDela > menor.altura) menor = (indice: indice, altura: alturaDela);
  }
  if (menor != null) {
    return (indiceDaVersao: menor.indice, qualidade: null, rotulo: _rotuloDaAltura(menor.altura));
  }

  if (servidorConverte) {
    for (final degrau in _degraus) {
      final alturaDele = degrau.resolutionHeight!;
      if (altura != null && alturaDele >= altura) continue;
      if (kbps != null && degrau.videoBitrateKbps! >= kbps) continue;
      return (indiceDaVersao: null, qualidade: degrau, rotulo: _rotuloDaAltura(alturaDele));
    }
  }

  // Convertendo, o codec do arquivo não chega ao aparelho: trocar de arquivo não muda nada.
  if (atual == null || altura == null || !qualidadeAtual.isOriginal) return null;
  final codecAtual = _codec(atual);
  for (final (indice, versao) in versoes.indexed) {
    final codec = _codec(versao);
    if (versao.id == atual.id || _altura(versao) != altura || codec == null || codec == codecAtual) continue;
    if (_pesaMais(versao, kbps) || !isVersionPlayable(versao)) continue;
    return (indiceDaVersao: indice, qualidade: null, rotulo: '${_rotuloDaAltura(altura)} $codec');
  }
  return null;
}

/// O aparelho não abre o formato desta versão: a primeira outra que ele abre, ou `null`.
AlternativaDeReproducao? outraVersaoQueToca({required List<MediaVersion> versoes, required MediaVersion? atual}) {
  for (final (indice, versao) in versoes.indexed) {
    if (versao.id == atual?.id || !isVersionPlayable(versao)) continue;
    final resolucao = _resolucao(versao);
    return (
      indiceDaVersao: indice,
      qualidade: null,
      rotulo: resolucao == null ? '${indice + 1}' : resolutionDisplayLabel(resolucao),
    );
  }
  return null;
}

/// A regra da TV, nos dois avisos: a primeira outra versão que toca, com o nome que o servidor deu.
AlternativaDeReproducao? primeiraOutraVersao({required List<MediaVersion> versoes, required MediaVersion? atual}) {
  for (final (indice, versao) in versoes.indexed) {
    if (versao.id == atual?.id || !isVersionPlayable(versao)) continue;
    final nome = versao.videoResolution?.trim() ?? '';
    final altura = versao.height;
    return (
      indiceDaVersao: indice,
      qualidade: null,
      rotulo: nome.isNotEmpty ? nome : (altura != null ? '${altura}p' : '${indice + 1}'),
    );
  }
  return null;
}

int? _menor(int? a, int? b) => a == null || b == null ? a ?? b : min(a, b);

bool _pesaMais(MediaVersion versao, int? kbps) => kbps != null && (versao.bitrate ?? 0) > kbps;

/// O nome da resolução vem antes da medida: 1920 × 800 é 1080p.
String? _resolucao(MediaVersion? versao) {
  if (versao == null) return null;
  final nome = versao.videoResolution?.trim() ?? '';
  return nome.isNotEmpty ? nome : resolutionLabelFromDimensions(versao.width, versao.height);
}

int? _altura(MediaVersion? versao) {
  final nome = _resolucao(versao)?.toLowerCase();
  return switch (nome) {
    null => null,
    'sd' => 480,
    'hd' => 720,
    '4k' || 'uhd' => 2160,
    '8k' => 4320,
    _ => int.tryParse(nome.replaceAll('p', '')),
  };
}

String _rotuloDaAltura(int altura) => resolutionDisplayLabel('$altura');

String? _codec(MediaVersion versao) => switch (versao.videoCodec?.toLowerCase()) {
  null || '' => null,
  'h264' || 'avc' || 'avc1' => 'H.264',
  'hevc' || 'h265' || 'hev1' => 'HEVC',
  'av1' || 'av01' => 'AV1',
  final outro => outro.toUpperCase(),
};
