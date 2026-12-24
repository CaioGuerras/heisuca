import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_dicas.dart';
import 'package:heisuca/cgflix/requests/cgflix_seerr.dart';
import 'package:heisuca/design/componentes/toque.dart';
import 'package:heisuca/exceptions/media_server_exceptions.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/media/media_version.dart';
import 'package:heisuca/services/alternativa_de_reproducao.dart';
import 'package:heisuca/services/playback_initialization_types.dart';
import 'package:heisuca/utils/dialogs.dart';
import 'package:heisuca/utils/platform_detector.dart';

/// O celular ganhou telas e textos novos; a Android TV fica como foi publicada.
/// Cada caso confere os dois lados, para o conserto de um não mudar o outro.
void main() {
  setUp(() => LocaleSettings.setLocale(AppLocale.pt));
  tearDown(TvDetectionService.debugReset);

  void naTv(bool valor) => TvDetectionService.debugSetTvOverride(valor);

  test('a dica "Por onde começar" fala do menu de cada aparelho', () {
    naTv(true);
    expect(CgflixDica.navegacao.resumo, 'Use Início, Biblioteca, Baixados e Você na barra de baixo.');
    expect(
      CgflixDica.navegacao.texto,
      'Na barra de baixo, Início mostra os destaques e Biblioteca abre seu acervo. '
      'Baixados reúne os vídeos para ver sem internet. '
      'Você reúne sua conta, os perfis e as configurações.',
    );
    naTv(false);
    expect(CgflixDica.navegacao.resumo, 'A barra de baixo leva a Início, Explorar, Minha lista e Baixados.');
  });

  test('pedido recusado por falta de permissão', () {
    naTv(true);
    expect(cgflixMotivoDaRecusa(403, null), 'Sua conta não tem permissão para pedir. Fale com o Caio.');
    naTv(false);
    expect(cgflixMotivoDaRecusa(403, null), contains('Fale com o responsável pelo servidor.'));
    for (final tv in [true, false]) {
      naTv(tv);
      expect(cgflixMotivoDaRecusa(409, null), 'Esse título já foi pedido.');
      expect(cgflixMotivoDaRecusa(500, 'Quota exceeded'), 'Você chegou ao limite de pedidos por agora.');
    }
  });

  test('erro 403 ao tocar', () {
    final recusa = MediaServerHttpException(type: MediaServerHttpErrorType.unknown, statusCode: 403, message: 'x');
    naTv(true);
    expect(classifyPlaybackFailure(recusa).message, contains('Cada conta assiste em até 2 telas ao mesmo tempo'));
    naTv(false);
    expect(classifyPlaybackFailure(recusa).message, contains('Ele pode limitar quantas telas tocam ao mesmo tempo'));
  });

  for (final (tv, trecho) in [(true, 'limite de 2 telas ao mesmo tempo'), (false, 'limite de telas ao mesmo tempo')]) {
    testWidgets('aviso de limite do servidor ${tv ? 'na TV' : 'no celular'}', (tester) async {
      naTv(tv);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) =>
                TextButton(onPressed: () => showServerLimitDialog(context), child: const Text('abrir')),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.textContaining(trecho), findsOneWidget);
      expect(find.byType(AlertDialog), tv ? findsOneWidget : findsNothing);
    });

    testWidgets('item escolhido sem ação ${tv ? 'segue apagado na TV' : 'fica com a tinta cheia no celular'}', (
      tester,
    ) async {
      naTv(tv);
      await tester.pumpWidget(
        const MaterialApp(
          home: Toque(forma: StadiumBorder(), selecionado: true, child: SizedBox.square(dimension: 48)),
        ),
      );
      final opacidade = tester
          .widgetList<AnimatedOpacity>(find.descendant(of: find.byType(Toque), matching: find.byType(AnimatedOpacity)))
          .first
          .opacity;
      expect(opacidade, tv ? Toque.opacidadeInativo : 1.0);
    });
  }

  group('outra versão no player da TV', () {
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
}
