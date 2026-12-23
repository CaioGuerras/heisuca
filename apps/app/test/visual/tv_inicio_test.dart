// Início da TV (960×540 dp, densidade 2), para comparar com o app da Samsung.
//   HEISUCA_SNAPSHOT=1 flutter test test/visual/tv_inicio_test.dart --update-goldens
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_palette.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_home_screen.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/media/media_item.dart';
import 'package:heisuca/media/media_kind.dart';
import 'package:heisuca/services/settings_service.dart' as settings;
import 'package:heisuca/utils/platform_detector.dart';

import '../test_helpers/heisuca_p3_fixture.dart';
import '../test_helpers/prefs.dart';
import 'heisuca_snapshot.dart';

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

  final itens = [
    MediaItem.jellyfin(
      id: 'ep-1',
      serverId: 'srv-1',
      kind: MediaKind.episode,
      title: 'O exame de primeira classe começa',
      grandparentTitle: 'Frieren e a Jornada para o Além',
      parentIndex: 1,
      index: 18,
      year: 2023,
      contentRating: 'BR-12',
      genres: const ['Fantasia', 'Aventura'],
      summary:
          'Depois de derrotar o Rei Demônio, a elfa Frieren volta à estrada para entender as pessoas que passaram '
          'pela vida dela, com a aprendiz Fern e o guerreiro Stark.',
      durationMs: 24 * 60000,
      viewOffsetMs: 12 * 60000,
    ),
    for (final (n, nome) in const ['Deep Water', 'Divertida Mente 2', 'O Chaveiro', 'Buddy Daddies', 'Horimiya'].indexed)
      MediaItem.jellyfin(
        id: 'filme-$n',
        serverId: 'srv-1',
        kind: MediaKind.movie,
        title: nome,
        year: 2020 + n,
        contentRating: 'BR-${10 + 2 * n}',
        genres: const ['Drama'],
        summary: 'Uma sinopse curta.',
        durationMs: 100 * 60000,
        viewOffsetMs: (10 + 15 * n) * 60000,
      ),
  ];

  for (final (tema, variante) in [('glicinia', CgflixThemeVariant.glicinia), ('oled', CgflixThemeVariant.oled)]) {
    for (final (nome, teclas) in const [
      ('destaque', <LogicalKeyboardKey>[]),
      ('botao', [LogicalKeyboardKey.arrowRight]),
      ('fileira', [LogicalKeyboardKey.arrowDown]),
      ('filmes', [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowDown]),
    ]) {
      testWidgets('Início da TV: $tema, $nome', (tester) async {
        await heisucaLoadFonts();
        tester.view.physicalSize = const Size(1920, 1080);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          fixture.wrap(
            MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: cgflixAppTheme(variante),
              home: Scaffold(body: HeisucaTvHomeScreen(continueWatchingItems: itens, onOpenMenu: () {})),
            ),
          ),
        );
        for (var i = 0; i < 40 && find.text('Séries').evaluate().isEmpty; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();
        for (final tecla in teclas) {
          await tester.sendKeyEvent(tecla);
          await tester.pumpAndSettle();
          await tester.pump(const Duration(milliseconds: 150));
          await tester.pumpAndSettle();
        }
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/tv_inicio_${tema}_$nome.png'));
      }, skip: !heisucaSnapshotEnabled);
    }
  }
}
