import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/heisuca/abertura_celular/abertura_do_celular.dart';
import 'package:heisuca/heisuca/heisuca_news.dart';
import 'package:heisuca/services/device_performance.dart';
import 'package:heisuca/services/settings_service.dart';

import '../test_helpers/prefs.dart';

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    await SettingsService.getInstance();
  });
  tearDown(DevicePerformance.debugReset);

  Future<int Function()> abrir(WidgetTester tester, {Future<bool>? preload}) async {
    var vezes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AberturaDoCelular(key: UniqueKey(), preloadFuture: preload, onAnimationFinished: () => vezes++),
      ),
    );
    return () => vezes;
  }

  /// Anda [segundos] em quadros de 20 ms, como um aparelho anda.
  Future<void> andar(WidgetTester tester, double segundos) async {
    for (var i = 0; i < segundos * 50; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> fechar(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  testWidgets('na primeira vez ela é inteira, depois é curta', (tester) async {
    var terminou = await abrir(tester);
    await andar(tester, 6.5);
    expect(terminou(), 0);
    await andar(tester, .5);
    expect(terminou(), 1);
    await fechar(tester);

    terminou = await abrir(tester);
    await andar(tester, 1.5);
    expect(terminou(), 0);
    await andar(tester, .3);
    expect(terminou(), 1);
    await andar(tester, 8);
    expect(terminou(), 1);
    await fechar(tester);
  });

  testWidgets('volta a ser inteira quando o app é atualizado', (tester) async {
    final prefs = SettingsService.instanceOrNull!.prefs;
    await prefs.setString('heisuca.abertura.versao', '1.0.0');
    final terminou = await abrir(tester);
    await andar(tester, 3);
    expect(terminou(), 0);
    expect(prefs.getString('heisuca.abertura.versao'), heisucaNewsVersion);
    await andar(tester, 4);
    expect(terminou(), 1);
    await fechar(tester);
  });

  testWidgets('um toque pula para o nome', (tester) async {
    final terminou = await abrir(tester);
    await andar(tester, 1);
    await tester.tapAt(const Offset(200, 300));
    await andar(tester, .2);
    expect(terminou(), 0);
    await andar(tester, .2);
    expect(terminou(), 1);
    await tester.tapAt(const Offset(200, 300));
    await andar(tester, 7);
    expect(terminou(), 1);
    await fechar(tester);
  });

  testWidgets('espera o Início carregar, mas não mais que 4 s', (tester) async {
    await SettingsService.instanceOrNull!.prefs.setString('heisuca.abertura.versao', heisucaNewsVersion);
    final inicio = Completer<bool>();
    var terminou = await abrir(tester, preload: inicio.future);
    await andar(tester, 2.5);
    expect(terminou(), 0);
    inicio.complete(false);
    await andar(tester, .1);
    expect(terminou(), 1);
    await fechar(tester);

    terminou = await abrir(tester, preload: Completer<bool>().future);
    await andar(tester, 3.8);
    expect(terminou(), 0);
    await andar(tester, .4);
    expect(terminou(), 1);
    await fechar(tester);
  });

  testWidgets('erro no Início não prende a abertura', (tester) async {
    await SettingsService.instanceOrNull!.prefs.setString('heisuca.abertura.versao', heisucaNewsVersion);
    final terminou = await abrir(tester, preload: Future<bool>.delayed(Duration.zero, () => throw StateError('rede')));
    await andar(tester, 2);
    expect(terminou(), 1);
    expect(tester.takeException(), isNull);
    await fechar(tester);
  });

  testWidgets('aparelho lento não estica a abertura', (tester) async {
    final terminou = await abrir(tester);
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(terminou(), 1);
    await fechar(tester);
  });

  testWidgets('com movimento reduzido, mostra o nome parado e termina na hora', (tester) async {
    DevicePerformance.debugReset(autoReduced: true);
    final terminou = await abrir(tester);
    await tester.pump();
    expect(terminou(), 1);
    expect(tester.binding.transientCallbackCount, 0);
    // A inteira fica guardada para quando o movimento voltar.
    expect(SettingsService.instanceOrNull!.prefs.getString('heisuca.abertura.versao'), isNull);
    await fechar(tester);
  });

  testWidgets('girar o aparelho no meio não quebra nem recomeça', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    final terminou = await abrir(tester);
    await andar(tester, 3);
    tester.view.physicalSize = const Size(844, 390);
    await andar(tester, 3.5);
    expect(terminou(), 0);
    await andar(tester, .5);
    expect(terminou(), 1);
    expect(tester.takeException(), isNull);
    await fechar(tester);
  });

  testWidgets('quem usa leitor de tela sabe que pode pular', (tester) async {
    final semantica = tester.ensureSemantics();
    await abrir(tester);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Heisuca')),
      isSemantics(label: 'Heisuca', hint: 'Toque para pular a abertura', hasTapAction: true),
    );
    semantica.dispose();
    await fechar(tester);
  });
}
