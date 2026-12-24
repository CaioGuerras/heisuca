import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/media/media_version.dart';
import 'package:heisuca/models/transcode_quality_preset.dart';
import 'package:heisuca/services/alternativa_de_reproducao.dart';

MediaVersion _versao(String id, {int? largura, int? altura, String? resolucao, int? kbps, String codec = 'h264'}) =>
    MediaVersion(id: id, width: largura, height: altura, videoResolution: resolucao, videoCodec: codec, bitrate: kbps);

final _4k = _versao('4k', largura: 3840, altura: 2160, resolucao: '4k', kbps: 40000);
final _1080 = _versao('1080', largura: 1920, altura: 1080, resolucao: '1080', kbps: 9000);
final _720 = _versao('720', largura: 1280, altura: 720, resolucao: '720', kbps: 4000);

AlternativaDeReproducao? _leve(
  List<MediaVersion> versoes,
  MediaVersion? atual, {
  TranscodeQualityPreset qualidade = TranscodeQualityPreset.original,
  bool converte = false,
}) => alternativaMaisLeve(versoes: versoes, atual: atual, qualidadeAtual: qualidade, servidorConverte: converte);

void main() {
  group('Vídeo chegando devagar', () {
    test('nunca oferece uma versão mais pesada', () {
      expect(_leve([_1080, _4k], _1080), isNull);
      expect(_leve([_4k, _1080], _1080), isNull);
    });

    test('4K desce para a versão em 1080p, mesmo com a de 720p antes na lista', () {
      final alternativa = _leve([_720, _4k, _1080], _4k, converte: true)!;
      expect(alternativa.indiceDaVersao, 2);
      expect(alternativa.qualidade, isNull);
      expect(alternativa.rotulo, '1080p');
    });

    test('pula a versão menor que pesa mais', () {
      final gorda = _versao('gorda', largura: 1280, altura: 720, resolucao: '720', kbps: 15000);
      expect(_leve([_1080, gorda], _1080), isNull);
    });

    test('sem outra versão, pede 720p ao servidor que converte', () {
      final alternativa = _leve([_1080], _1080, converte: true)!;
      expect(alternativa.indiceDaVersao, isNull);
      expect(alternativa.qualidade, TranscodeQualityPreset.p720_3mbps);
      expect(alternativa.rotulo, '720p');
    });

    test('sem outra versão e sem conversão, não oferece nada', () {
      expect(_leve([_1080], _1080), isNull);
      expect(_leve(const [], null), isNull);
    });

    test('720p desce para 480p, e em 480p não há mais para onde descer', () {
      final alternativa = _leve([_720], _720, converte: true)!;
      expect(alternativa.qualidade, TranscodeQualityPreset.p480_1_5mbps);
      expect(alternativa.rotulo, '480p');
      expect(_leve([_720], _720, qualidade: TranscodeQualityPreset.p480_1_5mbps, converte: true), isNull);
    });

    test('conta com a qualidade já convertida, não com o arquivo', () {
      final alternativa = _leve([_4k, _1080], _4k, qualidade: TranscodeQualityPreset.p720_4mbps, converte: true)!;
      expect(alternativa.indiceDaVersao, isNull);
      expect(alternativa.rotulo, '480p');
    });

    test('filme em cinemascope é 1080p, não 800p', () {
      final corte = _versao('corte', largura: 1920, altura: 800, kbps: 8000);
      expect(_leve([_4k, corte], _4k)!.rotulo, '1080p');
      expect(_leve([corte], corte, converte: true)!.rotulo, '720p');
    });

    test('versão sem medidas: pede 720p, porque não dá para comparar', () {
      final semMedida = _versao('x');
      expect(_leve([semMedida, _1080], semMedida, converte: true)!.rotulo, '720p');
      expect(_leve([semMedida], null, converte: true)!.rotulo, '720p');
    });

    test('mesma altura só vale com outro codec, sem pesar mais, e o rótulo diz qual', () {
      final hevc = _versao('hevc', largura: 1920, altura: 1080, resolucao: '1080', kbps: 9000, codec: 'hevc');
      expect(_leve([hevc, _1080], hevc)!.rotulo, '1080p H.264');
      expect(_leve([hevc, _1080], hevc, converte: true)!.rotulo, '720p');
      final outra1080 = _versao('outra', largura: 1920, altura: 1080, resolucao: '1080', kbps: 9000);
      expect(_leve([_1080, outra1080], _1080), isNull);
    });
  });

  group('Formato sem suporte', () {
    test('oferece a primeira outra versão que toca, com o rótulo legível', () {
      final alternativa = outraVersaoQueToca(versoes: [_4k, _1080], atual: _4k)!;
      expect(alternativa.indiceDaVersao, 1);
      expect(alternativa.rotulo, '1080p');
      expect(outraVersaoQueToca(versoes: [_1080, _4k], atual: _1080)!.rotulo, '4K');
    });

    test('sem resolução conhecida, o rótulo é o número da versão', () {
      expect(outraVersaoQueToca(versoes: [_4k, _versao('x')], atual: _4k)!.rotulo, '2');
    });

    test('sem outra versão, não oferece nada', () {
      expect(outraVersaoQueToca(versoes: [_4k], atual: _4k), isNull);
    });
  });
}
