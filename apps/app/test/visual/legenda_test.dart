// Aparência da legenda no celular.
//   HEISUCA_SNAPSHOT=1 flutter test test/visual/legenda_test.dart --update-goldens
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/features/configuracoes/cena_da_previa.dart';
import 'package:heisuca/features/configuracoes/tela_legenda.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/services/settings_service.dart';

import '../test_helpers/cgflix_config_harness.dart';
import 'heisuca_snapshot.dart';

void main() {
  prepararConfiguracoes();
  setUpAll(() => LocaleSettings.setLocale(AppLocale.pt));
  setUp(() => LocaleSettings.setLocaleSync(AppLocale.pt));
  tearDown(() => LocaleSettings.setLocaleSync(AppLocale.en));

  Future<void> foto(
    WidgetTester tester,
    String nome, {
    Size tamanho = const Size(412, 914),
    double letra = 1,
    CgflixThemeVariant tema = CgflixThemeVariant.isis,
    List<String> toques = const [],
    Map<Pref<Object>, Object> ajustes = const {},
  }) async {
    await tester.runAsync(heisucaLoadFonts);
    // A barra de status e a de gestos de um celular de hoje (dpr 1,5 no harness).
    final deitado = tamanho.width > tamanho.height;
    final folga = deitado ? const FakeViewPadding(left: 60, bottom: 30) : const FakeViewPadding(top: 60, bottom: 36);
    tester.view
      ..padding = folga
      ..viewPadding = folga;
    addTearDown(tester.view.reset);
    await montarConfiguracoes(tester, tema, letra, const TelaLegenda(), tamanho: tamanho);
    await tester.runAsync(() => precacheImage(CenaDaPrevia.imagem, tester.element(find.byType(TelaLegenda))));
    for (final MapEntry(key: ajuste, value: valor) in ajustes.entries) {
      await SettingsService.instance.write(ajuste, valor);
    }
    for (final chave in toques) {
      await tester.ensureVisible(find.byKey(ValueKey(chave)));
      await tester.tap(find.byKey(ValueKey(chave)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/legenda_$nome.png'));
  }

  group('legenda', () {
    testWidgets('começo', (t) => foto(t, 'a_comeco'));
    testWidgets('caixa azul grande', (t) async {
      await foto(t, 'b_caixa', ajustes: {SettingsService.subtitleFontSize: 52}, toques: ['cor-#A9DDF0', 'fundo-caixa']);
    });
    testWidgets('sem fundo', (t) => foto(t, 'c_nenhum', toques: ['fundo-nenhum']));
    testWidgets('tema claro', (t) => foto(t, 'd_claro', tema: CgflixThemeVariant.heitor));
    testWidgets('pequeno, letra 130 %', (t) => foto(t, 'e_mini', tamanho: const Size(360, 640), letra: 1.3));
    testWidgets('deitado', (t) => foto(t, 'f_deitado', tamanho: const Size(914, 412)));
    testWidgets('cor fora da lista', (t) async {
      await foto(
        t,
        'g_outra_cor',
        ajustes: {
          SettingsService.subtitleTextColor: '#00FFFF',
          SettingsService.subtitleFontSize: 96,
          SettingsService.subtitlePosition: 0,
          SettingsService.subtitleItalic: true,
          SettingsService.subtitleBold: true,
        },
      );
    });
    testWidgets('tablet', (t) => foto(t, 'h_tablet', tamanho: const Size(800, 1280)));
  }, skip: !heisucaSnapshotEnabled);
}
