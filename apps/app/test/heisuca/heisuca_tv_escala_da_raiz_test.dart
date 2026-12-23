import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/main.dart' as app;
import 'package:heisuca/services/settings_service.dart';
import 'package:heisuca/utils/platform_detector.dart';

import '../test_helpers/prefs.dart';

/// A TV Android pode informar qualquer densidade. As telas fora do `HeisucaTvCanvas` (entrada, menu, atualizações,
/// diálogos) medem em dp: sem uma raiz fixa, um painel de 640×360 dp deixa tudo 50 % maior e corta os botões.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    TvDetectionService.debugSetAppleTVOverride(false);
    TvDetectionService.debugSetAutomotiveOverride(false);
    await SettingsService.getInstance();
  });

  tearDown(() {
    TvDetectionService.debugSetTvOverride(null);
    TvDetectionService.debugSetAppleTVOverride(null);
    TvDetectionService.debugSetAutomotiveOverride(null);
    SettingsService.resetForTesting();
  });

  Future<(MediaQueryData, Rect)> medir(
    WidgetTester tester, {
    required Size painel,
    required double densidade,
    double letra = 1,
    bool tv = true,
  }) async {
    TvDetectionService.debugSetTvOverride(tv);
    tester.view.physicalSize = painel;
    tester.view.devicePixelRatio = densidade;
    tester.platformDispatcher.textScaleFactorTestValue = letra;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    late MediaQueryData dentro;
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, filho) => app.rootShell(filho),
        home: Builder(
          builder: (context) {
            dentro = MediaQuery.of(context);
            return const SizedBox.expand(key: Key('tela'));
          },
        ),
      ),
    );
    final caixa = tester.renderObject<RenderBox>(find.byKey(const Key('tela')));
    return (dentro, MatrixUtils.transformRect(caixa.getTransformTo(null), Offset.zero & caixa.size));
  }

  const paineis = [
    ('1080p com densidade 480', Size(1920, 1080), 3.0),
    ('720p com densidade 320', Size(1280, 720), 2.0),
    ('720p com densidade 160', Size(1280, 720), 1.0),
    ('1080p com densidade 160', Size(1920, 1080), 1.0),
    ('4K com densidade 320', Size(3840, 2160), 2.0),
  ];
  for (final (nome, painel, densidade) in paineis) {
    testWidgets('$nome trabalha em 960×540 e ocupa a tela toda', (tester) async {
      final (dentro, area) = await medir(tester, painel: painel, densidade: densidade);
      expect(dentro.size.width, closeTo(960, .01));
      expect(dentro.size.height, closeTo(540, .01));
      expect(dentro.devicePixelRatio, closeTo(painel.width / 960, .001));
      expect(area.left, closeTo(0, .01));
      expect(area.top, closeTo(0, .01));
      expect(area.width * densidade, closeTo(painel.width, .5));
      expect(area.height * densidade, closeTo(painel.height, .5));
    });
  }

  testWidgets('a TV comum e a de 720p tvdpi não ganham camada nenhuma', (tester) async {
    for (final (painel, densidade) in [(const Size(1920, 1080), 2.0), (const Size(1280, 720), 1.33125)]) {
      final (dentro, _) = await medir(tester, painel: painel, densidade: densidade);
      expect(dentro.devicePixelRatio, densidade);
      expect(dentro.size, painel / densidade);
    }
  });

  testWidgets('a letra do sistema na TV vai até 130 %', (tester) async {
    expect((await medir(tester, painel: const Size(1920, 1080), densidade: 2, letra: 2)).$1.textScaler.scale(10), 13);
    expect(
      (await medir(tester, painel: const Size(1920, 1080), densidade: 2, letra: 1.15)).$1.textScaler.scale(10),
      closeTo(11.5, .001),
    );
    expect((await medir(tester, painel: const Size(1920, 1080), densidade: 3, letra: 2)).$1.textScaler.scale(10), 13);
  });

  testWidgets('celular e aparelho em pé ficam como estão', (tester) async {
    final (celular, _) = await medir(tester, painel: const Size(2400, 1080), densidade: 3, letra: 2, tv: false);
    expect(celular.size, const Size(800, 360));
    expect(celular.textScaler.scale(10), 20);
    final (emPe, _) = await medir(tester, painel: const Size(1080, 2400), densidade: 3);
    expect(emPe.size, const Size(360, 800));
  });
}
