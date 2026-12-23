import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_menu.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/services/settings_service.dart' as settings;
import 'package:heisuca/utils/platform_detector.dart';

import '../test_helpers/heisuca_p3_fixture.dart';
import '../test_helpers/prefs.dart';

/// O menu da TV tinha letra de 40 px num painel de 1080p (a TV Samsung usa 24) e só 7 itens cabiam:
/// "Trocar perfil" e "Ajustes" ficavam escondidos embaixo.
void main() {
  late HeisucaP3Fixture fixture;

  setUp(() async {
    resetSharedPreferencesForTest();
    await LocaleSettings.setLocale(AppLocale.pt);
    TvDetectionService.debugSetTvOverride(true);
    fixture = HeisucaP3Fixture();
    await fixture.initialize(settings.ThemeMode.dark);
  });
  tearDown(() => TvDetectionService.debugSetTvOverride(null));

  Future<void> abrir(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    late BuildContext contexto;
    await tester.pumpWidget(
      fixture.wrap(
        MaterialApp(
          theme: cgflixAppTheme(CgflixThemeVariant.glicinia),
          home: Builder(
            builder: (context) {
              contexto = context;
              return const Scaffold(body: SizedBox.expand());
            },
          ),
        ),
      ),
    );
    unawaited(HeisucaTvMenu.show(contexto, onSelectDestination: (_) {}));
    await tester.pumpAndSettle();
  }

  /// Onde o texto aparece de fato na tela, já com a escala aplicada (em dp de uma TV de 960×540).
  Rect naTela(WidgetTester tester, String texto) {
    final caixa = tester.renderObject<RenderBox>(find.text(texto));
    return Rect.fromPoints(caixa.localToGlobal(Offset.zero), caixa.localToGlobal(caixa.size.bottomRight(Offset.zero)));
  }

  testWidgets('todos os itens cabem na tela, dentro da margem segura, sem rolar', (tester) async {
    await abrir(tester);
    for (final rotulo in [
      ...HeisucaTvMenu.destinos,
      'Modo infantil',
      'Minha retrospectiva',
      'Trocar perfil',
      'Ajustes',
    ]) {
      final area = naTela(tester, rotulo);
      expect(area.top, greaterThanOrEqualTo(27), reason: rotulo);
      expect(area.bottom, lessThanOrEqualTo(540 - 27), reason: rotulo);
      expect(area.left, greaterThanOrEqualTo(48), reason: rotulo);
    }
  });

  testWidgets('a letra e o passo entre itens ficam no tamanho da TV Samsung', (tester) async {
    await abrir(tester);
    final inicio = naTela(tester, 'Início');
    // Samsung: letra de 24 px e um item a cada 76 px, ou 12 e 38 dp.
    expect(inicio.height, inInclusiveRange(12, 18));
    expect(naTela(tester, 'Filmes').center.dy - inicio.center.dy, inInclusiveRange(34, 40));
  });
}
