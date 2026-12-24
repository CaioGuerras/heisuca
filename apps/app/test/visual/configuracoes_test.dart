// Configurações do celular, com conta de exemplo.
//   HEISUCA_SNAPSHOT=1 flutter test test/visual/configuracoes_test.dart --update-goldens
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/features/configuracoes/tela_configuracoes.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/screens/settings/playback_settings_screen.dart';
import 'package:heisuca/screens/settings/settings_screen.dart';

import '../test_helpers/cgflix_config_harness.dart';
import 'heisuca_snapshot.dart';

const _celular = Size(412, 914);

void main() {
  prepararConfiguracoes();
  setUpAll(() => LocaleSettings.setLocale(AppLocale.pt));
  setUp(() => LocaleSettings.setLocaleSync(AppLocale.pt));
  tearDown(() => LocaleSettings.setLocaleSync(AppLocale.en));

  Future<void> foto(
    WidgetTester tester,
    String nome, {
    Widget tela = const TelaConfiguracoes(),
    Size tamanho = _celular,
    double letra = 1,
    CgflixThemeVariant tema = CgflixThemeVariant.isis,
    String? tocarEm,
  }) async {
    await tester.runAsync(heisucaLoadFonts);
    await montarConfiguracoes(tester, tema, letra, tela, tamanho: tamanho);
    if (tocarEm != null) {
      await tester.ensureVisible(find.text(tocarEm));
      await tester.tap(find.text(tocarEm));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 120));
      }
    }
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/config_$nome.png'));
  }

  Widget secao(HeisucaSettingsSection qual) => SettingsScreen(heisucaSection: qual);

  group('configurações', () {
    testWidgets('começo', (t) => foto(t, 'a_comeco'));
    testWidgets('inteira', (t) => foto(t, 'b_inteira', tamanho: const Size(412, 1320)));
    testWidgets('tema claro', (t) => foto(t, 'c_claro', tema: CgflixThemeVariant.heitor));
    testWidgets('letra 130 %', (t) => foto(t, 'd_letra', letra: 1.3));
    testWidgets('pequeno', (t) => foto(t, 'e_mini', tamanho: const Size(360, 640), letra: 1.3));
    testWidgets('deitado', (t) => foto(t, 'f_deitado', tamanho: const Size(914, 412)));
    testWidgets('painel de qualidade', (t) => foto(t, 'g_qualidade', tocarEm: 'Qualidade'));
    testWidgets('painel de idioma', (t) => foto(t, 'h_idioma', tocarEm: 'Áudio'));
    testWidgets('gestos', (t) => foto(t, 'i_gestos', tela: const PlaybackSettingsScreen()));
    testWidgets('avançado', (t) => foto(t, 'j_avancado', tela: const PlaybackSettingsScreen(cgflixTechnical: true)));
    testWidgets('som e legenda', (t) => foto(t, 'k_som', tela: secao(HeisucaSettingsSection.subtitles)));
    testWidgets(
      'legenda de anime',
      (t) => foto(
        t,
        'k_anime',
        tela: const PlaybackSettingsScreen(cgflixTechnical: true),
        tamanho: const Size(412, 2700),
        tocarEm: 'Estilo da legenda de anime',
      ),
    );
    testWidgets('baixar', (t) => foto(t, 'l_baixar', tela: secao(HeisucaSettingsSection.downloads)));
    testWidgets('diagnóstico', (t) => foto(t, 'm_diagnostico', tela: secao(HeisucaSettingsSection.diagnostics)));
    testWidgets('servidores', (t) => foto(t, 'n_servidores', tela: secao(HeisucaSettingsSection.sources)));
  }, skip: !heisucaSnapshotEnabled);
}
