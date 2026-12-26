import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_config_itens.dart';
import 'package:heisuca/cgflix/cgflix_dicas.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/cgflix/requests/cgflix_seerr.dart';
import 'package:heisuca/database/tvos_database_recovery_store.dart';
import 'package:heisuca/design/componentes/toque.dart';
import 'package:heisuca/exceptions/media_server_exceptions.dart';
import 'package:heisuca/heisuca/abertura_celular/abertura_do_celular.dart';
import 'package:heisuca/heisuca/heisuca_login_screen.dart' show heisucaPassosDaConexaoRapida;
import 'package:heisuca/heisuca/heisuca_opening_splash.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/main.dart';
import 'package:heisuca/media/media_version.dart';
import 'package:heisuca/screens/settings/settings_screen.dart';
import 'package:heisuca/services/alternativa_de_reproducao.dart';
import 'package:heisuca/services/playback_initialization_types.dart';
import 'package:heisuca/utils/dialogs.dart';
import 'package:heisuca/utils/platform_detector.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../test_helpers/cgflix_config_harness.dart';
import '../test_helpers/prefs.dart';

enum _Em { tv, computador, celular }

/// O celular ganhou telas e textos novos; a Android TV e o computador ficam como foram publicados, salvo a
/// ajuda da Conexão Rápida na TV.
/// Cada caso confere os três lados, para o conserto de um não mudar o outro.
void main() {
  setUp(() => LocaleSettings.setLocale(AppLocale.pt));
  tearDown(() {
    TvDetectionService.debugReset();
    PlatformDetector.debugSetIsDesktopOSOverride(null);
  });

  void em(_Em aparelho) {
    TvDetectionService.debugSetTvOverride(aparelho == _Em.tv);
    PlatformDetector.debugSetIsDesktopOSOverride(aparelho == _Em.computador);
  }

  const comoAntes = [_Em.tv, _Em.computador];

  test('o nome da cor da legenda só muda no celular', () {
    for (final aparelho in comoAntes) {
      em(aparelho);
      expect(cgflixSubtitleColorName('#ffff00'), 'Amarelo');
      for (final cor in ['#F3DE7A', '#A9DDF0', '#B9E3B4']) {
        expect(cgflixSubtitleColorName(cor), 'Personalizada', reason: '$aparelho $cor');
      }
    }
    em(_Em.celular);
    expect(['#f3de7a', '#A9DDF0', '#B9E3B4', '#FFFF00', '#123456'].map(cgflixSubtitleColorName), [
      'Amarelo',
      'Azul',
      'Verde',
      'Amarelo',
      'Personalizada',
    ]);
  });

  test('a dica "Por onde começar" fala do menu de cada aparelho', () {
    for (final aparelho in comoAntes) {
      em(aparelho);
      expect(CgflixDica.navegacao.resumo, 'Use Início, Biblioteca, Baixados e Você na barra de baixo.');
      expect(
        CgflixDica.navegacao.texto,
        'Na barra de baixo, Início mostra os destaques e Biblioteca abre seu acervo. '
        'Baixados reúne os vídeos para ver sem internet. '
        'Você reúne sua conta, os perfis e as configurações.',
      );
    }
    em(_Em.celular);
    expect(CgflixDica.navegacao.resumo, 'A barra de baixo leva a Início, Explorar, Minha lista e Baixados.');
  });

  // As ajudas da Conexão Rápida mudaram na TV na 2.0.58, a pedido: o celular passou a autorizar o código.
  test('a dica "Ver na TV" manda autorizar pelo celular; no computador fica como antes', () {
    em(_Em.computador);
    expect(
      CgflixDica.verNaTv.texto,
      'Na Samsung e na LG, use nossos apps de TV; no Fire TV, Google TV/Android TV, Roku e Apple TV, '
      'use um app compatível com Jellyfin ou Plex.\n\n'
      'No Jellyfin, escolha Quick Connect na TV e autorize o código pelo site do servidor onde você já entrou. '
      'No Plex, abra plex.tv/link no celular, entre na sua conta Plex e digite o código da TV.\n\n'
      'Para espelhar, use a função do seu celular e da TV, como Smart View ou Transmitir tela.',
    );
    em(_Em.tv);
    expect(
      CgflixDica.verNaTv.texto,
      'Na Samsung e na LG, use nossos apps de TV; no Fire TV, Google TV/Android TV, Roku e Apple TV, '
      'use um app compatível com Jellyfin ou Plex.\n\n'
      'No Jellyfin, escolha Conexão Rápida (Quick Connect) na TV. '
      'No celular, abra o Heisuca, toque na sua foto e em "Autorizar aparelho", e digite o código da TV. '
      'Também vale pelo site do servidor onde você já entrou. '
      'No Plex, abra plex.tv/link no celular, entre na sua conta Plex e digite o código da TV.\n\n'
      'Para espelhar, use a função do seu celular e da TV, como Smart View ou Transmitir tela.',
    );
    em(_Em.celular);
    expect(CgflixDica.verNaTv.texto, contains('Aqui no celular, toque na sua foto'));
    expect(CgflixDica.verNaTv.texto, contains('toque na sua foto e em "Autorizar aparelho"'));
    expect(CgflixDica.verNaTv.texto, contains('plex.tv/link'));
  });

  test('os passos da Conexão Rápida apontam para o Heisuca do celular; no computador ficam como antes', () {
    em(_Em.computador);
    expect(
      heisucaPassosDaConexaoRapida(),
      '1. No seu computador ou celular, abra o Jellyfin no navegador\n'
      '2. Vá em Configurações > Conexão Rápida\n'
      '3. Digite o código acima para autorizar',
    );
    em(_Em.tv);
    expect(
      heisucaPassosDaConexaoRapida(),
      '1. No celular em que você já entrou, abra o Heisuca\n'
      '2. Toque na sua foto e em "Autorizar aparelho"\n'
      '3. Digite o código acima\n'
      'Também vale pelo Jellyfin no navegador, em Quick Connect.',
    );
    em(_Em.celular);
    expect(
      heisucaPassosDaConexaoRapida(),
      '1. Em outro celular que já entrou, abra o Heisuca\n'
      '2. Toque na sua foto e em "Autorizar aparelho"\n'
      '3. Digite o código acima\n\n'
      'Também vale pelo Jellyfin no navegador, em Quick Connect.',
    );
  });

  test('pedido recusado por falta de permissão', () {
    for (final aparelho in comoAntes) {
      em(aparelho);
      expect(cgflixMotivoDaRecusa(403, null), 'Sua conta não tem permissão para pedir. Fale com o Caio.');
    }
    em(_Em.celular);
    expect(cgflixMotivoDaRecusa(403, null), contains('Fale com o responsável pelo servidor.'));
    for (final aparelho in _Em.values) {
      em(aparelho);
      expect(cgflixMotivoDaRecusa(409, null), 'Esse título já foi pedido.');
      expect(cgflixMotivoDaRecusa(500, 'Quota exceeded'), 'Você chegou ao limite de pedidos por agora.');
    }
  });

  test('erro 403 ao tocar', () {
    final recusa = MediaServerHttpException(type: MediaServerHttpErrorType.unknown, statusCode: 403, message: 'x');
    for (final aparelho in comoAntes) {
      em(aparelho);
      expect(classifyPlaybackFailure(recusa).message, contains('Cada conta assiste em até 2 telas ao mesmo tempo'));
    }
    em(_Em.celular);
    expect(classifyPlaybackFailure(recusa).message, contains('Ele pode limitar quantas telas tocam ao mesmo tempo'));
  });

  for (final aparelho in _Em.values) {
    final celular = aparelho == _Em.celular;

    testWidgets('aviso de limite do servidor: ${aparelho.name}', (tester) async {
      em(aparelho);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: aparelho == _Em.computador ? TargetPlatform.windows : TargetPlatform.android),
          home: Builder(
            builder: (context) =>
                TextButton(onPressed: () => showServerLimitDialog(context), child: const Text('abrir')),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(celular ? 'limite de telas ao mesmo tempo' : 'limite de 2 telas ao mesmo tempo'),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), celular ? findsNothing : findsOneWidget);
    });

    testWidgets('item escolhido sem ação só fica com a tinta cheia no celular: ${aparelho.name}', (tester) async {
      em(aparelho);
      await tester.pumpWidget(
        const MaterialApp(
          home: Toque(forma: StadiumBorder(), selecionado: true, child: SizedBox.square(dimension: 48)),
        ),
      );
      final opacidade = tester
          .widgetList<AnimatedOpacity>(find.descendant(of: find.byType(Toque), matching: find.byType(AnimatedOpacity)))
          .first
          .opacity;
      expect(opacidade, celular ? 1.0 : Toque.opacidadeInativo);
    });
  }

  for (final aparelho in _Em.values) {
    testWidgets('a abertura nova é só do celular: $aparelho', (tester) async {
      resetSharedPreferencesForTest();
      em(aparelho);
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: SetupScreen(
              databaseRecoveryOutcome: TvosDatabaseRecoveryOutcome.recoveryRequired,
              initializeAuthServices: false,
              debugRecoveryRequiredRouter: (_, _) {},
            ),
          ),
        ),
      );
      final celular = aparelho == _Em.celular;
      expect(find.byType(AberturaDoCelular), celular ? findsOneWidget : findsNothing);
      expect(find.byType(HeisucaOpeningSplash), celular ? findsNothing : findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpWidget(const SizedBox());
    });
  }

  group('outra versão no player da TV e do computador', () {
    MediaVersion versao(String id, {String? resolucao, int? altura, String codec = 'h264'}) =>
        MediaVersion(id: id, videoCodec: codec, videoResolution: resolucao, height: altura, parts: const []);

    test('é a primeira que toca, seja maior ou menor, com o nome que o servidor deu', () {
      final atual = versao('a', resolucao: '1080');
      final escolha = primeiraOutraVersao(
        versoes: [
          atual,
          versao('b', resolucao: ' 2160 '),
        ],
        atual: atual,
      );
      expect(escolha?.indiceDaVersao, 1);
      expect(escolha?.qualidade, isNull);
      expect(escolha?.rotulo, '2160');
    });

    test('sem nome, usa a altura; sem altura, o número da versão', () {
      final atual = versao('a');
      expect(primeiraOutraVersao(versoes: [atual, versao('b', altura: 800)], atual: atual)?.rotulo, '800p');
      expect(primeiraOutraVersao(versoes: [atual, versao('b')], atual: atual)?.rotulo, '2');
      expect(primeiraOutraVersao(versoes: [atual], atual: atual), isNull);
    });
  });

  group('a linha "Teste completo" das Configurações', () {
    prepararConfiguracoes();
    setUp(() => LocaleSettings.setLocale(AppLocale.pt));

    for (final (aparelho, pacote, aparece) in [
      (_Em.tv, 'app.heisuca.player.teste.home', false),
      (_Em.computador, 'app.heisuca.player.teste.home', false),
      (_Em.celular, 'app.heisuca.player', false),
      (_Em.celular, 'app.heisuca.player.teste.home', true),
    ]) {
      testWidgets('${aparelho.name}, $pacote: ${aparece ? 'aparece' : 'não aparece'}', (tester) async {
        PackageInfo.setMockInitialValues(
          appName: 'Heisuca',
          packageName: pacote,
          version: '2.0.57',
          buildNumber: '1',
          buildSignature: '',
        );
        em(aparelho);
        await montarConfiguracoes(
          tester,
          CgflixThemeVariant.isis,
          1,
          const SettingsScreen(heisucaSection: HeisucaSettingsSection.diagnostics),
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(find.text('Teste completo'), aparece ? findsOneWidget : findsNothing);
      });
    }
  });
}
