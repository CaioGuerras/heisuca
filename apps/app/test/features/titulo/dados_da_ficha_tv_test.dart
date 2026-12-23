import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/features/titulo/dados_da_ficha_tv.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/media/ids.dart';
import 'package:heisuca/media/media_file_info.dart';
import 'package:heisuca/media/media_item.dart';
import 'package:heisuca/media/media_kind.dart';
import 'package:heisuca/media/media_version.dart';

MediaStreamDetails _video({int largura = 1920, int altura = 1080, String codec = 'hevc', MediaVideoRange? faixa}) =>
    MediaStreamDetails(
      kind: MediaStreamKind.video,
      ordinal: 1,
      width: largura,
      height: altura,
      codec: codec,
      videoRange: faixa ?? MediaVideoRange.unknown,
    );

MediaStreamDetails _audio(String idioma, {int canais = 6, String? titulo}) =>
    MediaStreamDetails(kind: MediaStreamKind.audio, ordinal: 1, languageCode: idioma, channels: canais, title: titulo);

MediaStreamDetails _legenda(String idioma) =>
    MediaStreamDetails(kind: MediaStreamKind.subtitle, ordinal: 1, languageCode: idioma);

MediaFileVersion _arquivo(List<MediaStreamDetails> faixas, {String? id, int? tamanho}) => MediaFileVersion(
  id: id,
  parts: [MediaFilePart(fileSize: tamanho, streams: faixas)],
);

final _filme = PlexMediaItem(
  id: 'filme',
  kind: MediaKind.movie,
  title: 'A Viagem',
  directors: const ['Hayao Miyazaki'],
  genres: const ['Animação', 'Fantasia'],
  studio: 'Studio Ghibli',
  serverId: ServerId('casa'),
);

void main() {
  setUp(() async => LocaleSettings.setLocale(AppLocale.pt));
  tearDown(() => LocaleSettings.setLocaleSync(AppLocale.en));

  group('linha curta', () {
    test('diz só o que ajuda a escolher, na ordem imagem, som e idioma', () {
      final arquivo = _arquivo([
        _video(largura: 3840, altura: 1600, faixa: MediaVideoRange.dolbyVisionHdr10),
        _audio('eng', canais: 8, titulo: 'TrueHD Atmos'),
        _audio('por'),
        _legenda('por'),
      ]);
      expect(linhaCurtaDe(arquivo), '4K · Dolby Vision · Atmos · Dublado · Legendado');
    });

    test('1080p comum em japonês, com legenda', () {
      expect(linhaCurtaDe(_arquivo([_video(), _audio('jpn', canais: 2), _legenda('por')])), 'Legendado');
    });

    test('HDR10, HDR10+ e HLG viram "HDR"; português do Brasil também é "Dublado"', () {
      for (final faixa in [
        MediaVideoRange.hdr,
        MediaVideoRange.hdr10,
        MediaVideoRange.hdr10Plus,
        MediaVideoRange.hlg,
      ]) {
        expect(linhaCurtaDe(_arquivo([_video(faixa: faixa), _audio('pt-BR')])), 'HDR · 5.1 · Dublado');
      }
    });

    test('sem arquivo ou sem nada a dizer, a linha some', () {
      expect(linhaCurtaDe(null), isNull);
      expect(linhaCurtaDe(_arquivo([_video(), _audio('jpn', canais: 2)])), isNull);
      expect(linhaCurtaDe(const MediaFileVersion()), isNull);
    });
  });

  group('ficha técnica', () {
    test('filme completo', () {
      final arquivo = _arquivo([
        _video(faixa: MediaVideoRange.sdr),
        _audio('por'),
        _audio('eng'),
        _audio('eng'),
        _legenda('eng'),
        _legenda('por'),
        _legenda('spa'),
      ], tamanho: 2469606195);
      expect(fichaTecnicaDe(_filme, arquivo), [
        ('Direção', 'Hayao Miyazaki'),
        ('Gêneros', 'Animação, Fantasia'),
        ('Estúdio', 'Studio Ghibli'),
        ('Vídeo', '1080p · H.265 · SDR'),
        ('Áudio', 'Português 5.1, Inglês 5.1'),
        ('Legendas', 'Português e mais 2'),
        ('Tamanho', '2,3 GB'),
      ]);
    });

    test('o que o servidor não disse aparece como "Não informado"', () {
      final nada = PlexMediaItem(id: 'x', kind: MediaKind.movie, title: 'X', serverId: ServerId('casa'));
      final ficha = fichaTecnicaDe(nada, const MediaFileVersion());
      expect(ficha.map((linha) => linha.$2).toSet(), {'Não informado'});
      expect(ficha.map((linha) => linha.$1), contains('Direção'));
    });

    test('legendas sem português: lista os idiomas; sem legenda nenhuma, "Não tem"', () {
      String legendas(List<MediaStreamDetails> faixas) =>
          fichaTecnicaDe(_filme, _arquivo([_video(), ...faixas])).firstWhere((linha) => linha.$1 == 'Legendas').$2;
      expect(legendas([_legenda('eng'), _legenda('spa')]), 'Inglês, Espanhol');
      expect(legendas([_legenda('por')]), 'Português');
      expect(legendas([]), 'Não tem');
    });

    test('sem os dados do arquivo, fica só o que é da obra', () {
      expect(fichaTecnicaDe(_filme, null).map((linha) => linha.$1), ['Direção', 'Gêneros', 'Estúdio']);
    });
  });

  group('arquivo da versão escolhida', () {
    const versoes = [MediaVersion(id: 'a'), MediaVersion(id: 'b')];

    test('casa pelo id, mesmo em outra ordem', () {
      final info = MediaFileInfo(
        versions: [
          _arquivo(const [], id: 'b'),
          _arquivo(const [], id: 'a'),
        ],
      );
      expect(arquivoDaVersao(info, versoes, 0)?.id, 'a');
      expect(arquivoDaVersao(info, versoes, 1)?.id, 'b');
    });

    test('sem id, casa pela posição se as listas têm o mesmo tamanho', () {
      final info = MediaFileInfo(versions: [_arquivo(const [], tamanho: 1), _arquivo(const [], tamanho: 2)]);
      expect(arquivoDaVersao(info, versoes, 1)?.totalFileSize, 2);
    });

    test('sem versões conhecidas vale o primeiro arquivo; sem dados, nada', () {
      final info = MediaFileInfo(versions: [_arquivo(const [], id: 'z')]);
      expect(arquivoDaVersao(info, const [], 0)?.id, 'z');
      expect(arquivoDaVersao(null, versoes, 0), isNull);
      expect(arquivoDaVersao(const MediaFileInfo(), versoes, 0), isNull);
    });
  });
}
