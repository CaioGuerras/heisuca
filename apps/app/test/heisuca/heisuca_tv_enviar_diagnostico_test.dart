import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_settings_screen.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/media/ids.dart';
import 'package:heisuca/services/settings_service.dart' as settings;
import 'package:heisuca/utils/platform_detector.dart';

import '../test_helpers/backend_client_fixtures.dart';
import '../test_helpers/heisuca_p3_fixture.dart';
import '../test_helpers/prefs.dart';

/// "Enviar diagnóstico": nada sai do aparelho sozinho. Só o OK da pessoa manda, e só ao servidor dela.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HeisucaP3Fixture fixture;

  setUp(() async {
    resetSharedPreferencesForTest();
    await LocaleSettings.setLocale(AppLocale.pt);
    TvDetectionService.debugSetTvOverride(true);
    fixture = HeisucaP3Fixture();
    await fixture.initialize(settings.ThemeMode.dark);
    // Cada teste escolhe o seu servidor; o da fixture também é Jellyfin e mostraria a linha.
    fixture.manager.removeServer(ServerId('srv-1'));
  });

  tearDown(() {
    TvDetectionService.debugSetTvOverride(null);
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  final linha = find.byKey(const ValueKey('tv-ajuste-Enviar diagnóstico'));
  Finder naLinha(String texto) => find.descendant(of: linha, matching: find.text(texto));

  Future<void> montar(WidgetTester tester, {Future<String> Function()? diagnostico}) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      fixture.wrap(
        MaterialApp(
          theme: cgflixDarkTheme(),
          home: HeisucaTvSettingsScreen(montarDiagnostico: diagnostico ?? () async => 'texto do diagnóstico'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  }

  /// Liga um Jellyfin falso e devolve os envios que chegaram nele.
  List<http.Request> ligarServidor(FutureOr<http.Response> Function() resposta) {
    final envios = <http.Request>[];
    fixture.manager.debugRegisterJellyfinClientForTesting(
      testJellyfinClient(
        httpClient: MockClient((pedido) async {
          if (pedido.url.path != '/ClientLog/Document') return http.Response('{}', 404);
          envios.add(pedido);
          return resposta();
        }),
      ),
    );
    return envios;
  }

  Future<void> descerAteALinha(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      final foco = FocusManager.instance.primaryFocus?.context;
      if (foco != null &&
          find
              .descendant(of: find.byWidget(foco.widget), matching: find.text('Enviar diagnóstico'))
              .evaluate()
              .isNotEmpty) {
        return;
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    fail('o foco não chegou em "Enviar diagnóstico"');
  }

  http.Response recebido() =>
      http.Response(jsonEncode({'FileName': 'upload.log'}), 200, headers: {'content-type': 'application/json'});

  testWidgets('sem servidor Jellyfin a linha não aparece', (tester) async {
    await montar(tester);
    expect(linha, findsNothing);
  });

  testWidgets('abrir os Ajustes e passar pela linha não envia nada', (tester) async {
    final envios = ligarServidor(recebido);
    var montagens = 0;
    await montar(
      tester,
      diagnostico: () async {
        montagens++;
        return 'texto';
      },
    );
    await descerAteALinha(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(montagens, 0);
    expect(envios, isEmpty);
    expect(naLinha('Manda ao seu servidor o modelo da TV, a fluidez e os erros do app'), findsOneWidget);
  });

  testWidgets('OK envia uma vez só, mostra "Enviando…" e depois "Enviado"', (tester) async {
    final espera = Completer<http.Response>();
    final envios = ligarServidor(() => espera.future);
    await montar(tester);
    await descerAteALinha(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(naLinha('Enviando…'), findsOneWidget);
    // OK de novo no meio do envio não manda outro.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 50));

    espera.complete(recebido());
    await tester.pumpAndSettle();
    expect(naLinha('Enviado'), findsOneWidget);
    expect(naLinha('O seu servidor recebeu; avise quem cuida dele'), findsOneWidget);
    expect(envios, hasLength(1));
    expect(utf8.decode(envios.single.bodyBytes), 'texto do diagnóstico');
  });

  testWidgets('servidor que não recebe: diz isso', (tester) async {
    ligarServidor(() => http.Response('', 403));
    await montar(tester);
    await descerAteALinha(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(naLinha('Não disponível'), findsOneWidget);
    expect(naLinha('Este servidor não recebe diagnósticos'), findsOneWidget);
  });

  testWidgets('falha: diz o que fazer, e o OK tenta de novo', (tester) async {
    var codigo = 503;
    final envios = ligarServidor(() => codigo == 200 ? recebido() : http.Response('', codigo));
    await montar(tester);
    await descerAteALinha(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(naLinha('Não foi enviado'), findsOneWidget);
    expect(naLinha('Confira a internet da TV e aperte OK para tentar de novo'), findsOneWidget);

    codigo = 200;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(naLinha('Enviado'), findsOneWidget);
    expect(envios, hasLength(2));
  });

  testWidgets('sair da tela no meio do envio não quebra nada', (tester) async {
    final espera = Completer<http.Response>();
    ligarServidor(() => espera.future);
    await montar(tester);
    await descerAteALinha(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpWidget(const SizedBox.shrink());
    espera.complete(recebido());
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
  });
}
