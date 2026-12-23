import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_dicas.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/heisuca/heisuca_news.dart';
import 'package:heisuca/heisuca/heisuca_select_service_screen.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/screens/settings/about_screen.dart';
import 'package:heisuca/screens/settings/add_jellyfin_screen.dart';
import 'package:heisuca/screens/settings/licenses_screen.dart';
import 'package:heisuca/services/settings_service.dart' as settings;
import 'package:heisuca/utils/platform_detector.dart';

import '../test_helpers/heisuca_p3_fixture.dart';
import '../test_helpers/prefs.dart';

/// Muitas TVs comem até 5 % da imagem em cada borda. Estas telas nasceram no celular e encostavam o
/// botão Voltar e os textos a 12–24 dp da lateral, dentro da faixa que some.
void main() {
  late HeisucaP3Fixture fixture;

  setUp(() async {
    resetSharedPreferencesForTest();
    await LocaleSettings.setLocale(AppLocale.pt);
    fixture = HeisucaP3Fixture();
    await fixture.initialize(settings.ThemeMode.dark);
  });
  tearDown(() => TvDetectionService.debugSetTvOverride(null));

  final telas = <String, Widget Function()>{
    'dicas': () => const CgflixDicasScreen(),
    'licenças': () => const LicensesScreen(),
    'novidades': () => const HeisucaNewsScreen(),
    'serviço': () => const HeisucaSelectServiceScreen(),
    'jellyfin': () => const AddJellyfinScreen(),
    'sobre': () => const AboutScreen(),
  };

  Future<Rect> conteudo(WidgetTester tester, Widget tela, {required bool tv}) async {
    TvDetectionService.debugSetTvOverride(tv);
    tester.view.physicalSize = tv ? const Size(1920, 1080) : const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(fixture.wrap(MaterialApp(theme: cgflixAppTheme(CgflixThemeVariant.glicinia), home: tela)));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pump(const Duration(milliseconds: 500));
    Rect? tudo;
    for (final elemento in find.byWidgetPredicate((w) => w is RichText || w is EditableText).evaluate()) {
      final caixa = elemento.renderObject! as RenderBox;
      if (!caixa.hasSize || caixa.size.isEmpty) continue;
      final area = MatrixUtils.transformRect(caixa.getTransformTo(null), Offset.zero & caixa.size);
      tudo = tudo?.expandToInclude(area) ?? area;
    }
    await tester.pumpWidget(const SizedBox.shrink());
    // A tela do Jellyfin procura servidores na rede por alguns segundos.
    await tester.pump(const Duration(seconds: 15));
    return tudo!;
  }

  for (final MapEntry(key: nome, value: tela) in telas.entries) {
    testWidgets('na TV, a tela de $nome respeita os 5 % da borda', (tester) async {
      final area = await conteudo(tester, tela(), tv: true);
      expect(area.left, greaterThanOrEqualTo(48));
      expect(area.right, lessThanOrEqualTo(960 - 48));
      expect(area.top, greaterThanOrEqualTo(27));
    });
  }

  testWidgets('no celular, a margem da TV não entra', (tester) async {
    final area = await conteudo(tester, const CgflixDicasScreen(), tv: false);
    expect(area.left, lessThan(390 * 0.05));
  });
}
