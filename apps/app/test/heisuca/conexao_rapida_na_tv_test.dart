import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/heisuca/heisuca_login_screen.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/main.dart' as app;
import 'package:heisuca/services/settings_service.dart' as settings;
import 'package:heisuca/utils/platform_detector.dart';

import '../test_helpers/heisuca_p3_fixture.dart';
import '../visual/heisuca_snapshot.dart';
import '../test_helpers/prefs.dart';

/// Servidor local que entrega um código e nunca o aprova: o modal fica na espera, como na vida real.
Future<HttpServer> _servidorQueDaCodigo() async {
  final servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  servidor.listen((pedido) {
    final corpo = switch (pedido.uri.path) {
      '/System/Info/Public' => {'Id': 'srv-1', 'ServerName': 'Sala', 'Version': '10.11.0'},
      '/QuickConnect/Enabled' => true,
      '/QuickConnect/Initiate' => {'Code': '482913', 'Secret': 'segredo-de-teste'},
      '/QuickConnect/Connect' => {'Authenticated': false},
      _ => null,
    };
    pedido.response
      ..statusCode = corpo == null ? 404 : 200
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(corpo));
    unawaited(pedido.response.close());
  });
  return servidor;
}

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

  // nome, painel em px, densidade, letra do sistema.
  const formas = [
    ('padrao', Size(1920, 1080), 2.0, 1.0),
    ('grande', Size(1280, 720), 2.0, 1.0),
    ('pequena', Size(1920, 1080), 1.0, 1.0),
    ('letra130', Size(1920, 1080), 2.0, 1.3),
  ];

  testWidgets('a ajuda da Conexão Rápida cabe na TV em qualquer tamanho de painel', (tester) async {
    void usar(Size painel, double densidade, double letra) {
      tester.view.physicalSize = painel;
      tester.view.devicePixelRatio = densidade;
      tester.platformDispatcher.textScaleFactorTestValue = letra;
    }

    await tester.runAsync(heisucaLoadFonts);
    usar(const Size(1920, 1080), 2, 1);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final antes = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = antes);
    final servidor = (await tester.runAsync(_servidorQueDaCodigo))!;

    await tester.pumpWidget(
      fixture.wrap(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: cgflixAppTheme(CgflixThemeVariant.glicinia),
          builder: (_, filho) => app.rootShell(filho),
          home: const HeisucaLoginScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));
    tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const ValueKey('heisuca-login-server')),
                matching: find.byType(EditableText),
              ),
            )
            .controller
            .text =
        'http://127.0.0.1:${servidor.port}';
    await tester.pump();
    await tester.tap(find.byTooltip('Conexão Rápida'));
    // A resposta vem pela rede de verdade: até 30 s reais, com o relógio do teste quase parado (6 s).
    for (var i = 0; i < 600 && find.text('482 913').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.text('482 913'), findsOneWidget);

    for (final (forma, painel, densidade, letra) in formas) {
      usar(painel, densidade, letra);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull, reason: forma);
      final tela = Offset.zero & (painel / densidade);
      for (final texto in ['Conexão Rápida Heisuca', heisucaPassosDaConexaoRapida(), 'Cancelar']) {
        final area = tester.getRect(find.text(texto));
        expect(tela.contains(area.topLeft) && tela.contains(area.bottomRight), isTrue, reason: '$forma: $texto $area');
      }
      if (heisucaSnapshotEnabled) {
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('../visual/out/qc_tv_$forma.png'));
      }
    }

    // Fecha a tela e deixa a última pergunta ao servidor terminar.
    await tester.pumpWidget(const SizedBox.shrink());
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(seconds: 2));
    }
    await tester.runAsync(() => servidor.close(force: true));
  });
}
