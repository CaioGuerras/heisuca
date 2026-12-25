import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/database/app_database.dart';
import 'package:heisuca/heisuca/teste_completo/piloto.dart';
import 'package:heisuca/heisuca/teste_completo/piloto_do_celular.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/providers/playback_state_provider.dart';
import 'package:heisuca/services/settings_service.dart' as settings;
import 'package:heisuca/services/video_volume_controller.dart';
import 'package:heisuca/utils/platform_detector.dart';
import 'package:heisuca/widgets/overlay_sheet.dart';
import 'package:heisuca/widgets/video_controls/player_chrome_controller.dart';
import 'package:heisuca/widgets/video_controls/video_controls.dart';
import 'package:heisuca/widgets/video_controls/widgets/player_toast_indicator.dart';
import '../../test_helpers/heisuca_p3_fixture.dart';
import '../../test_helpers/media_items.dart';
import '../../test_helpers/player_hud_fixture.dart';
import '../../test_helpers/prefs.dart';

class _Player extends HeisucaHudPlayer {
  @override
  Future<void> playOrPause() => state.playing ? pause() : play();
}

/// O piloto nos controles do player de verdade, com o vídeo de mentira.
/// O vídeo nativo só se prova no emulador ou no aparelho.
void main() {
  late HeisucaP3Fixture fixture;
  late _Player player;
  late PlayerChromeController chrome;
  late ValueNotifier<bool> imagem;
  late PilotoDoCelular piloto;

  Future<void> montar(WidgetTester tester, {required bool comImagem}) async {
    await tester.runAsync(() async {
      resetSharedPreferencesForTest();
      TvDetectionService.debugSetTvOverride(false);
      PlatformDetector.debugSetIsDesktopOSOverride(false);
      fixture = HeisucaP3Fixture();
      await fixture.initialize(settings.ThemeMode.dark);
      await LocaleSettings.setLocale(AppLocale.pt);
      await initializeDateFormatting('pt');
    });
    addTearDown(() async {
      await tester.runAsync(() async {
        await LocaleSettings.setLocale(AppLocale.en);
        await fixture.dispose();
      });
    });
    tester.view.physicalSize = const Size(986, 444);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    player = _Player();
    final volume = VideoVolumeController(
      player: player,
      settings: settings.SettingsService.instanceOrNull!,
      initialVolume: 100,
    );
    chrome = PlayerChromeController();
    final toast = PlayerToastController();
    imagem = ValueNotifier(comImagem);
    for (final fim in [player.dispose, volume.dispose, chrome.dispose, toast.dispose, imagem.dispose]) {
      addTearDown(fim);
    }
    await tester.pumpWidget(
      fixture.wrap(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => PlaybackStateProvider()),
            Provider<AppDatabase>.value(value: fixture.db),
          ],
          child: MaterialApp(
            theme: cgflixAppTheme(CgflixThemeVariant.isis).copyWith(platform: TargetPlatform.android),
            home: Scaffold(
              body: OverlaySheetHost(
                child: PlexVideoControls(
                  player: player,
                  volumeController: volume,
                  metadata: testMediaItem(id: 'filme'),
                  toastController: toast,
                  canNavigateMediaItems: false,
                  chromeController: chrome,
                  hasFirstFrame: imagem,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    piloto = PilotoDoCelular(servidores: fixture.servers, baixados: fixture.downloads);
  }

  Future<void> desmontar(WidgetTester tester) async {
    chrome.cancelAutoHide();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('com o círculo de carregando na frente, ainda não há imagem na tela', (tester) async {
    await montar(tester, comImagem: false);
    expect(piloto.quadroPronto, isTrue, reason: 'o decodificador já tem a imagem');
    expect(piloto.imagemNaTela, isFalse, reason: 'a pessoa ainda vê o círculo');
    expect(piloto.tocarNoPlayer(BotaoDoPlayer.pausar), isFalse);

    imagem.value = true;
    await tester.pump(const Duration(milliseconds: 500));
    expect(piloto.imagemNaTela, isTrue);
    expect(piloto.tocarNoPlayer(BotaoDoPlayer.pausar), isTrue);
    await tester.pump(const Duration(milliseconds: 500));
    expect(piloto.pausado, isTrue);
    await desmontar(tester);
  });

  testWidgets('o toque em áudio e legendas abre o painel de faixas', (tester) async {
    await montar(tester, comImagem: true);
    expect(piloto.temFaixas, isTrue);
    expect(piloto.painelDeFaixas, isFalse);
    expect(piloto.tocarNoPlayer(BotaoDoPlayer.faixas), isTrue);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(piloto.painelDeFaixas, isTrue);
    await desmontar(tester);
  });
}
