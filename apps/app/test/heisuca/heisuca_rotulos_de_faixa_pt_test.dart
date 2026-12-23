// Rótulos de áudio e legenda no player da TV: nada de código técnico cru
// ("APPLICATION/X-SUBRIP") nem título em inglês quando o app está em português.
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/utils/codec_utils.dart';
import 'package:heisuca/utils/language_codes.dart';
import 'package:heisuca/utils/track_label_builder.dart';

void main() {
  group('Formato da legenda vindo do ExoPlayer', () {
    test('tipo MIME vira o nome curto', () {
      const casos = {
        'application/x-subrip': 'SRT',
        'text/vtt': 'VTT',
        'application/x-mp4-vtt': 'VTT',
        'text/x-ssa': 'ASS',
        'application/pgs': 'PGS',
        'application/vobsub': 'DVD',
        'application/dvbsubs': 'DVB',
        'application/x-quicktime-tx3g': 'MOV',
        'application/ttml+xml': 'TTML',
        'application/cea-608': 'CC',
        'application/cea-708': 'CC',
      };
      casos.forEach((mime, nome) => expect(CodecUtils.formatSubtitleCodec(mime), nome, reason: mime));
    });

    test('tipo MIME desconhecido não aparece com barra na tela', () {
      expect(CodecUtils.formatSubtitleCodec('application/x-novo'), 'NOVO');
      expect(CodecUtils.formatSubtitleCodec('text/qualquer'), 'QUALQUER');
    });
  });

  group('Com o app em português', () {
    setUpAll(() => LocaleSettings.setLocale(AppLocale.pt)); // carrega o português (biblioteca adiada)
    setUp(() => LocaleSettings.setLocaleSync(AppLocale.pt));
    tearDown(() => LocaleSettings.setLocaleSync(AppLocale.en));

    test('região 419 é América Latina', () {
      expect(LanguageCodes.getDisplayName('es-419'), 'Espanhol (América Latina)');
      expect(LanguageCodes.getDisplayName('pt-br'), 'Português (Brasil)');
    });

    TrackLabel legenda(String? idioma, String? titulo, {String codec = 'application/x-subrip', bool forcada = false}) =>
        TrackLabelBuilder.subtitleLabel(language: idioma, title: titulo, codec: codec, forced: forcada, index: 0);

    test('título que só repete idioma e região vai para a linha de cima', () {
      expect(legenda('spa', 'Latin America'), const TrackLabel('Espanhol (América Latina)', 'SRT'));
      expect(legenda('spa', 'Spanish (Latin America)'), const TrackLabel('Espanhol (América Latina)', 'SRT'));
      expect(legenda('por', 'Portuguese (Brazil)'), const TrackLabel('Português (Brasil)', 'SRT'));
      expect(legenda('por', 'Brazilian Portuguese'), const TrackLabel('Português (Brasil)', 'SRT'));
      expect(legenda('por', 'Brazilian'), const TrackLabel('Português (Brasil)', 'SRT'));
      expect(legenda('fre', 'Canadian'), const TrackLabel('Francês (Canadá)', 'SRT'));
      expect(legenda('jpn', 'Japanese'), const TrackLabel('Japonês', 'SRT'));
      expect(legenda('spa', 'European Spanish'), const TrackLabel('Espanhol (Espanha)', 'SRT'));
    });

    test('marca de surdos, comentário e forçada ficam em português', () {
      expect(legenda('eng', 'SDH'), const TrackLabel('Inglês', 'Para surdos (SDH) · SRT'));
      expect(legenda('eng', 'English [SDH]'), const TrackLabel('Inglês', 'Para surdos (SDH) · SRT'));
      expect(legenda('eng', 'Commentary'), const TrackLabel('Inglês', 'Comentários · SRT'));
      expect(legenda('por', 'Brazilian (Forced)', forcada: true).primary, 'Português (Brasil) (forçada)');
    });

    test('título escrito por alguém passa como está', () {
      expect(legenda('por', 'Tradução do grupo X'), const TrackLabel('Português', 'Tradução do grupo X · SRT'));
      expect(legenda('por', 'Brazil by Someone'), const TrackLabel('Português', 'Brazil by Someone · SRT'));
    });

    test('áudio segue a mesma regra', () {
      final r = TrackLabelBuilder.audioLabel(
        language: 'por',
        title: 'Portuguese (Brazil)',
        codec: 'audio/eac3',
        channels: 6,
        index: 0,
      );
      expect(r, const TrackLabel('Português (Brasil)', 'E-AC3 · 5.1'));
    });

    test('sem idioma, o título em inglês sozinho também é traduzido', () {
      expect(legenda(null, 'Portuguese (Brazil)'), const TrackLabel('Português (Brasil)', 'SRT'));
      expect(legenda('und', 'Spanish'), const TrackLabel('Espanhol', 'SRT'));
      expect(legenda('und', null).primary, isNot('UND'));
    });

    test('título de outro idioma não troca o idioma da faixa', () {
      expect(legenda('eng', 'Spanish'), const TrackLabel('Inglês', 'Espanhol · SRT'));
    });
  });

  test('em inglês os títulos seguem como sempre foram', () {
    expect(
      TrackLabelBuilder.subtitleLabel(language: 'spa', title: 'Latin America', codec: 'subrip', index: 0),
      const TrackLabel('Spanish', 'Latin America · SRT'),
    );
  });
}
