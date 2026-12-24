import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/features/casca/casca.dart';
import 'package:heisuca/heisuca/kids/heisuca_kids.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/navigation/profile_navigation_scope.dart';
import 'package:heisuca/profiles/active_profile_binder.dart';
import 'package:heisuca/profiles/plex_home_service.dart';
import 'package:heisuca/providers/catalog_sources_provider.dart';
import 'package:heisuca/providers/playback_state_provider.dart';
import 'package:heisuca/screens/main_screen.dart';
import 'package:heisuca/services/offline_watch_sync_service.dart';
import 'package:heisuca/services/settings_service.dart' as settings;
import 'package:heisuca/utils/platform_detector.dart';
import '../test_helpers/heisuca_p3_fixture.dart';
import '../test_helpers/prefs.dart';

class _Binder implements ActiveProfileBinder {
  @override
  void start({bool allowInitialPinPrompt = true}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PlexHome implements PlexHomeService {
  @override
  Future<void> start() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync extends ChangeNotifier implements OfflineWatchSyncService {
  @override
  void onServersConnected() {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _quadros(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

const _canalDeSaida = MethodChannel('app.heisuca/app_exit');

/// Voltar duas vezes no Início do celular guarda o app em segundo plano, como o botão Início.
/// Encerrar a tela fazia a abertura inteira passar de novo a cada volta ao app.
void main() {
  late HeisucaP3Fixture fixture;
  late List<String> saida;
  late List<String> sistema;

  Future<void> preparar({required bool? guardou}) async {
    resetSharedPreferencesForTest();
    TvDetectionService.debugSetTvOverride(false);
    PlatformDetector.debugSetIsDesktopOSOverride(false);
    PackageInfo.setMockInitialValues(
      appName: 'Heisuca',
      packageName: 'app.heisuca.player.teste.home',
      version: '2.0.57',
      buildNumber: '3042',
      buildSignature: '',
    );
    saida = [];
    sistema = [];
    final canais = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    canais.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      sistema.add(call.method);
      return null;
    });
    canais.setMockMethodCallHandler(const MethodChannel('window_manager'), (call) async => null);
    // [guardou] nulo = Android sem o método (aparelho com a parte nativa antiga).
    canais.setMockMethodCallHandler(_canalDeSaida, (call) async {
      saida.add(call.method);
      if (call.method == 'moveToBackground' && guardou == null) throw MissingPluginException();
      return call.method == 'moveToBackground' ? guardou : true;
    });
    HeisucaKids.instance.debugReset();
    fixture = HeisucaP3Fixture(scenario: 'normal');
    await fixture.initialize(settings.ThemeMode.dark);
  }

  tearDown(() {
    final canais = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    canais.setMockMethodCallHandler(const MethodChannel('window_manager'), null);
    canais.setMockMethodCallHandler(SystemChannels.platform, null);
    canais.setMockMethodCallHandler(_canalDeSaida, null);
    TvDetectionService.debugSetTvOverride(null);
    PlatformDetector.debugSetIsDesktopOSOverride(null);
    HeisucaKids.instance.debugReset();
  });

  Future<void> montar(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final navigator = GlobalKey<NavigatorState>();
    final observer = RouteObserver<PageRoute<dynamic>>();
    final avisos = GlobalKey<ScaffoldMessengerState>();
    profileNavigationRegistry.attachMainScaffoldMessenger(avisos);
    addTearDown(() => profileNavigationRegistry.detachMainScaffoldMessenger(avisos));
    await tester.pumpWidget(
      fixture.wrap(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => CatalogSourcesProvider()),
            ChangeNotifierProvider(create: (_) => PlaybackStateProvider()),
            Provider<ActiveProfileBinder>.value(value: _Binder()),
            Provider<PlexHomeService>.value(value: _PlexHome()),
            ChangeNotifierProvider<OfflineWatchSyncService>.value(value: _Sync()),
            ChangeNotifierProvider<HeisucaKids>.value(value: HeisucaKids.instance),
          ],
          child: MaterialApp(
            theme: cgflixDarkTheme(),
            navigatorKey: navigator,
            navigatorObservers: [observer],
            home: ProfileNavigationScope(
              navigatorKey: navigator,
              routeObserver: observer,
              mainScaffoldMessengerKey: avisos,
              child: const MainScreen(initialPromptHandled: true),
            ),
          ),
        ),
      ),
    );
    // A Início tem animação contínua: quadros com tempo fixo, sem esperar tudo parar.
    await _quadros(tester, 12);
    expect(find.byType(Casca), findsOneWidget);
  }

  Future<void> encerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 4));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await fixture.dispose();
    });
  }

  Future<void> voltar(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 300));
  }

  int encerramentos() =>
      saida.where((m) => m == 'requestExit').length + sistema.where((m) => m == 'SystemNavigator.pop').length;

  testWidgets('o primeiro voltar avisa; o segundo guarda o app sem encerrar a tela', (tester) async {
    await tester.runAsync(() => preparar(guardou: true));
    addTearDown(() => encerrar(tester));
    await montar(tester);

    await voltar(tester);
    expect(find.text(t.common.pressBackAgainToExit), findsOneWidget);
    expect(saida, isEmpty);
    expect(encerramentos(), 0);

    await voltar(tester);
    expect(encerramentos(), 0);
    expect(saida, ['moveToBackground']);
    expect(find.byType(Casca), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  for (final (nome, resposta) in [('recusar', false), ('não conhecer', null)]) {
    testWidgets('se o Android $nome o pedido, o segundo voltar ainda sai do app', (tester) async {
      await tester.runAsync(() => preparar(guardou: resposta));
      addTearDown(() => encerrar(tester));
      await montar(tester);

      await voltar(tester);
      await voltar(tester);
      await tester.pump();
      expect(saida, contains('moveToBackground'));
      expect(encerramentos(), 1);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }
}
