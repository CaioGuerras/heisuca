// Telas da TV em várias formas de painel (densidade e letra do sistema), pela raiz real do app.
//   HEISUCA_SNAPSHOT=1 flutter test test/visual/tv_tamanhos_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_dicas.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/cgflix/requests/cgflix_secure_store.dart';
import 'package:heisuca/heisuca/heisuca_login_screen.dart';
import 'package:heisuca/heisuca/heisuca_news.dart';
import 'package:heisuca/heisuca/heisuca_select_service_screen.dart';
import 'package:heisuca/heisuca/kids/heisuca_kids_opening.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_menu.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_pecas.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_settings_screen.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/main.dart' as app;
import 'package:heisuca/screens/settings/about_screen.dart';
import 'package:heisuca/screens/settings/add_jellyfin_screen.dart';
import 'package:heisuca/screens/settings/licenses_screen.dart';
import 'package:heisuca/screens/updates/update_settings_screen.dart';
import 'package:heisuca/services/playback_diagnostics.dart';
import 'package:heisuca/services/settings_service.dart' as settings;
import 'package:heisuca/services/updates/apk_installer.dart';
import 'package:heisuca/services/updates/update_controller.dart';
import 'package:heisuca/services/updates/update_feed_client.dart';
import 'package:heisuca/utils/platform_detector.dart';
import 'package:heisuca/widgets/tv_virtual_keyboard.dart';
import 'package:provider/provider.dart';

import '../test_helpers/heisuca_p3_fixture.dart';
import '../test_helpers/prefs.dart';
import 'heisuca_snapshot.dart';

void main() {
  const nativo = MethodChannel('app.heisuca/updates');
  late HeisucaP3Fixture fixture;
  late UpdateController atualizacoes;

  setUp(() async {
    resetSharedPreferencesForTest();
    await LocaleSettings.setLocale(AppLocale.pt);
    TvDetectionService.debugSetTvOverride(true);
    fixture = HeisucaP3Fixture();
    await fixture.initialize(settings.ThemeMode.dark);
    final pasta = await Directory.systemTemp.createTemp('heisuca-tv-tamanhos-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(nativo, (call) async {
      return switch (call.method) {
        'estado' => {'habilitado': true, 'build': 3032, 'versao': '2.0.47', 'espacoLivre': 999999999},
        _ => null,
      };
    });
    final config = ConfiguracaoAtualizacao(feed: 'https://feed.example/');
    atualizacoes = UpdateController(
      config: config,
      feed: UpdateFeedClient(config),
      instalador: ApkInstaller(diagnosticos: PlaybackDiagnosticStore(directory: () async => pasta)),
      settings: settings.SettingsService.instanceOrNull!,
      segredos: CgflixMemorySecureStore(),
      emReproducao: () => true,
      cache: () async => pasta,
    );
  });

  tearDown(() {
    atualizacoes.dispose();
    TvDetectionService.debugSetTvOverride(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(nativo, null);
  });

  // nome, painel em px, densidade, letra do sistema.
  const formas = [
    ('padrao', Size(1920, 1080), 2.0, 1.0),
    ('grande', Size(1280, 720), 2.0, 1.0),
    ('pequena', Size(1920, 1080), 1.0, 1.0),
    ('letra130', Size(1920, 1080), 2.0, 1.3),
  ];

  final telas = <String, (Widget Function(), void Function(BuildContext)?)>{
    'login': (() => const HeisucaLoginScreen(), null),
    'servico': (() => const HeisucaSelectServiceScreen(), null),
    'jellyfin': (() => const AddJellyfinScreen(), null),
    'atualizacoes': (() => UpdateSettingsScreen(controlador: atualizacoes), null),
    'ajustes': (() => const HeisucaTvSettingsScreen(), null),
    'sobre': (() => const AboutScreen(), null),
    'licencas': (() => const LicensesScreen(), null),
    'novidades': (() => const HeisucaNewsScreen(), null),
    'dicas': (() => const CgflixDicasScreen(), null),
    'infantil': (() => const HeisucaKidsOpening(variant: CgflixThemeVariant.glicinia, name: 'Bia'), null),
    'menu': (() => const Scaffold(body: SizedBox.expand()), (c) => HeisucaTvMenu.show(c, onSelectDestination: (_) {})),
    'sair': (() => const Scaffold(body: SizedBox.expand()), ConfirmarSaidaTv.mostrar),
    'teclado': (
      () => const Scaffold(body: SizedBox.expand()),
      (c) => showTvVirtualKeyboard(
        context: c,
        controller: TextEditingController(text: 'Frieren'),
      ),
    ),
  };

  for (final MapEntry(key: nome, value: (tela, abrir)) in telas.entries) {
    for (final (forma, painel, densidade, letra) in formas) {
      testWidgets('Tamanho na TV: $nome, $forma', (tester) async {
        await heisucaLoadFonts();
        tester.view.physicalSize = painel;
        tester.view.devicePixelRatio = densidade;
        tester.platformDispatcher.textScaleFactorTestValue = letra;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        if (nome == 'atualizacoes') await tester.runAsync(atualizacoes.iniciar);
        late BuildContext contexto;
        await tester.pumpWidget(
          fixture.wrap(
            ChangeNotifierProvider<UpdateController>.value(
              value: atualizacoes,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: cgflixAppTheme(CgflixThemeVariant.glicinia),
                builder: (_, filho) => app.rootShell(filho),
                home: Builder(
                  builder: (c) {
                    contexto = c;
                    return tela();
                  },
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
        await tester.pump(const Duration(milliseconds: 700));
        abrir?.call(contexto);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 120));
        }
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/tam_${nome}_$forma.png'));
        // Desmonta para soltar os relógios das animações.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 3));
      }, skip: !heisucaSnapshotEnabled);
    }
  }
}
