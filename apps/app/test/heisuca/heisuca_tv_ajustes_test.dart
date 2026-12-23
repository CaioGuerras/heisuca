import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/heisuca/heisuca_logo.dart';
import 'package:provider/provider.dart';

import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/cgflix/requests/cgflix_secure_store.dart';
import 'package:heisuca/design/tema.dart';
import 'package:heisuca/heisuca/theme/heisuca_base.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_area_segura.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_settings_screen.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/screens/updates/update_settings_screen.dart';
import 'package:heisuca/services/playback_diagnostics.dart';
import 'package:heisuca/services/settings_service.dart' as settings;
import 'package:heisuca/services/updates/apk_installer.dart';
import 'package:heisuca/services/updates/update_controller.dart';
import 'package:heisuca/services/updates/update_feed_client.dart';
import 'package:heisuca/utils/platform_detector.dart';

import '../test_helpers/heisuca_p3_fixture.dart';
import '../test_helpers/prefs.dart';

/// Ajustes da TV (Rosiel, Android TV, 2.0.45): na 1ª entrada as linhas ficavam coladas, a linha focada ia
/// de borda a borda e o 1º item aparecia cortado; "Atualizações" saía cortada no pé da tela.
///
/// Causa: a linha focada crescia 6 % sobre a largura inteira (passava da margem e da tela) e a borda de
/// foco engrossava de 1 para 3, o que mudava a altura da linha e empurrava as outras. Só a linha com foco
/// quebrava: ao voltar para a aba sem foco em linha nenhuma, tudo parecia normal; ao escolher uma opção,
/// o foco voltava a uma linha e quebrava de novo.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const nativo = MethodChannel('app.heisuca/updates');
  // Google TV 1080p: 960×540 dp, densidade 2. Margem segura de 5 %: 48 dp nas laterais, 27 dp em cima e embaixo.
  const tela = Size(960, 540);
  final areaSegura = Rect.fromLTRB(48, 27, tela.width - 48, tela.height - 27);

  late HeisucaP3Fixture fixture;
  late UpdateController atualizacoes;
  late Directory pasta;

  setUp(() async {
    resetSharedPreferencesForTest();
    await LocaleSettings.setLocale(AppLocale.pt);
    TvDetectionService.debugSetTvOverride(true);
    fixture = HeisucaP3Fixture();
    await fixture.initialize(settings.ThemeMode.dark);
    pasta = await Directory.systemTemp.createTemp('heisuca-tv-ajustes-');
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
      emReproducao: () => true, // sem consulta à rede no teste
      cache: () async => pasta,
    );
  });

  tearDown(() {
    atualizacoes.dispose();
    TvDetectionService.debugSetTvOverride(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(nativo, null);
  });

  Future<void> montar(WidgetTester tester, Widget tela0, {double letra = 1}) async {
    tester.view.physicalSize = tela * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      fixture.wrap(
        ChangeNotifierProvider<UpdateController>.value(
          value: atualizacoes,
          child: MaterialApp(
            theme: cgflixDarkTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(letra)),
              child: child!,
            ),
            home: tela0,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  }

  const itens = [
    'Áudio padrão',
    'Legenda padrão',
    'Tamanho da legenda',
    'Ainda está aí?',
    'Perfil',
    'Tema',
    'Desempenho na tela',
    'Enviar diagnóstico',
    'Atualizações',
    'Sobre',
    'Sair',
  ];

  /// Retângulo desenhado (com a escala do foco) dos itens que estão na tela.
  Map<String, Rect> visiveis(WidgetTester tester) => {
    for (final nome in itens)
      if (find.text(nome).evaluate().isNotEmpty) nome: tester.getRect(find.byKey(ValueKey('tv-ajuste-$nome'))),
  };

  String? nomeComFoco() {
    final contexto = FocusManager.instance.primaryFocus?.context;
    if (contexto == null) return null;
    for (final nome in itens) {
      if (find.descendant(of: find.byWidget(contexto.widget), matching: find.text(nome)).evaluate().isNotEmpty) {
        return nome;
      }
    }
    return null;
  }

  void dentroDaAreaSegura(WidgetTester tester, String quando) {
    final lista = tester.getRect(find.byType(Scrollable).first);
    for (final MapEntry(key: nome, value: linha) in visiveis(tester).entries) {
      // Linha cortada pela borda da lista (o pé de uma linha que ainda vai entrar) não conta; a com foco, sim.
      final inteira = lista.contains(linha.topLeft) && lista.contains(linha.bottomRight - const Offset(0.01, 0.01));
      if (!inteira && nomeComFoco() != nome) continue;
      expect(linha.left, greaterThanOrEqualTo(areaSegura.left), reason: '$quando: "$nome" encosta na esquerda $linha');
      expect(linha.right, lessThanOrEqualTo(areaSegura.right), reason: '$quando: "$nome" encosta na direita $linha');
      expect(inteira, isTrue, reason: '$quando: "$nome" com foco aparece cortado ($linha, lista $lista)');
      expect(linha.top, greaterThanOrEqualTo(areaSegura.top), reason: '$quando: "$nome" acima da margem $linha');
      expect(linha.bottom, lessThanOrEqualTo(areaSegura.bottom), reason: '$quando: "$nome" abaixo da margem $linha');
    }
  }

  /// Próximo item na ordem da lista.
  Future<void> proximo(WidgetTester tester, [int vezes = 1]) async {
    for (var i = 0; i < vezes; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
  }

  Finder linhaDe(String nome) => find.byKey(ValueKey('tv-ajuste-$nome'));
  Rect caixaDe(WidgetTester tester, String nome) => tester.getRect(linhaDe(nome));

  Future<void> tecla(WidgetTester tester, LogicalKeyboardKey tecla, [int vezes = 1]) async {
    for (var i = 0; i < vezes; i++) {
      await tester.sendKeyEvent(tecla);
      await tester.pumpAndSettle();
    }
  }

  Finder naLinha(String nome, String texto) => find.descendant(of: linhaDe(nome), matching: find.text(texto));

  /// Cor de fundo pintada pela linha.
  Color? fundoDe(WidgetTester tester, String nome) {
    final caixa = tester.widget<AnimatedContainer>(
      find.descendant(of: linhaDe(nome), matching: find.byType(AnimatedContainer)).first,
    );
    return (caixa.decoration! as ShapeDecoration).color;
  }

  settings.SettingsService ajustes() => settings.SettingsService.instanceOrNull!;

  testWidgets('Ajustes: uma coluna no meio da tela, em dois grupos, sem logotipo', (tester) async {
    await montar(tester, const HeisucaTvSettingsScreen());
    expect(find.byType(HeisucaLogo), findsNothing);
    // 1120 px no meio de 1920, com linhas de 76 px: em 960×540, metade.
    final audio = caixaDe(tester, 'Áudio padrão');
    expect(audio.left, closeTo(200, 0.01));
    expect(audio.width, closeTo(560, 0.01));
    expect(audio.height, closeTo(38, 0.01));
    var anterior = audio;
    for (final nome in [
      'Legenda padrão',
      'Tamanho da legenda',
      'Ainda está aí?',
      'Perfil',
      'Tema',
      'Desempenho na tela',
    ]) {
      final caixa = caixaDe(tester, nome);
      expect(caixa.left, closeTo(audio.left, 0.01), reason: nome);
      expect(caixa.width, closeTo(audio.width, 0.01), reason: nome);
      expect(caixa.height, closeTo(audio.height, 0.01), reason: nome);
      expect(caixa.top, greaterThanOrEqualTo(anterior.bottom - 0.01), reason: '$nome vem depois');
      anterior = caixa;
    }
    final reproducao = tester.getRect(find.text('Reprodução'));
    final aplicativo = tester.getRect(find.text('Aplicativo'));
    expect(reproducao.bottom, lessThanOrEqualTo(audio.top));
    expect(aplicativo.top, greaterThan(caixaDe(tester, 'Ainda está aí?').bottom));
    expect(aplicativo.bottom, lessThanOrEqualTo(caixaDe(tester, 'Perfil').top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ajustes: a linha com foco fica branca e só ela explica a opção', (tester) async {
    await montar(tester, const HeisucaTvSettingsScreen());
    final tema = TemaHeisuca.glicinia;
    expect(nomeComFoco(), 'Áudio padrão');
    expect(fundoDe(tester, 'Áudio padrão'), tema.botaoFundo);
    expect(fundoDe(tester, 'Legenda padrão')!.a, 0);
    const dicaDoAudio = 'Segue as preferências da sua conta no servidor';
    expect(naLinha('Áudio padrão', dicaDoAudio), findsOneWidget);
    expect(tester.widget<Text>(naLinha('Áudio padrão', 'Áudio padrão')).style!.color, tema.botaoTexto);
    await tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(nomeComFoco(), 'Legenda padrão');
    expect(fundoDe(tester, 'Áudio padrão')!.a, 0);
    expect(naLinha('Áudio padrão', dicaDoAudio), findsNothing);
    expect(fundoDe(tester, 'Legenda padrão'), tema.botaoFundo);
  });

  testWidgets('Ajustes: esquerda e direita trocam o valor, OK avança, e o foco não sai da linha', (tester) async {
    await montar(tester, const HeisucaTvSettingsScreen());
    await tecla(tester, LogicalKeyboardKey.arrowDown, 2);
    expect(nomeComFoco(), 'Tamanho da legenda');
    int tamanho() => ajustes().read(settings.SettingsService.subtitleFontSize);
    expect(tamanho(), 38);
    final direita = tester.getRect(naLinha('Tamanho da legenda', 'Normal (38)')).right;
    await tecla(tester, LogicalKeyboardKey.arrowRight);
    expect(tamanho(), 48);
    expect(tester.getRect(naLinha('Tamanho da legenda', 'Grande (48)')).right, closeTo(direita, 0.01));
    await tecla(tester, LogicalKeyboardKey.arrowLeft, 2);
    expect(tamanho(), 28);
    await tecla(tester, LogicalKeyboardKey.arrowLeft);
    expect(tamanho(), 48, reason: 'dá a volta');
    await tecla(tester, LogicalKeyboardKey.enter);
    expect(tamanho(), 28, reason: 'OK avança');
    expect(nomeComFoco(), 'Tamanho da legenda');
    // Numa linha que abre outra tela, a seta para o lado não faz nada.
    await tecla(tester, LogicalKeyboardKey.arrowDown, 2);
    expect(nomeComFoco(), 'Perfil');
    await tecla(tester, LogicalKeyboardKey.arrowRight);
    await tecla(tester, LogicalKeyboardKey.arrowLeft);
    expect(nomeComFoco(), 'Perfil');
    expect(find.byType(HeisucaTvSettingsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ajustes: o valor não anda quando a linha ganha foco', (tester) async {
    await montar(tester, const HeisucaTvSettingsScreen());
    final semFoco = tester.getRect(naLinha('Legenda padrão', 'Automática'));
    await tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(nomeComFoco(), 'Legenda padrão');
    final comFoco = tester.getRect(naLinha('Legenda padrão', 'Automática'));
    expect(comFoco.right, closeTo(semFoco.right, 0.01));
    expect(comFoco.left, closeTo(semFoco.left, 0.01));
  });

  testWidgets('Ajustes: a legenda tem as três escolhas da Samsung e grava cada uma', (tester) async {
    await montar(tester, const HeisucaTvSettingsScreen());
    await tecla(tester, LogicalKeyboardKey.arrowDown);
    settings.LegendaDaTv valor() => ajustes().read(settings.SettingsService.heisucaTvLegenda);
    expect(naLinha('Legenda padrão', 'Automática'), findsOneWidget);
    await tecla(tester, LogicalKeyboardKey.arrowRight);
    expect(valor(), settings.LegendaDaTv.portugues);
    expect(naLinha('Legenda padrão', 'Sempre em português'), findsOneWidget);
    await tecla(tester, LogicalKeyboardKey.arrowRight);
    expect(valor(), settings.LegendaDaTv.soForcadas);
    expect(naLinha('Legenda padrão', 'Só as forçadas'), findsOneWidget);
    await tecla(tester, LogicalKeyboardKey.arrowRight);
    expect(valor(), settings.LegendaDaTv.automatica);
  });

  testWidgets('Ajustes: esquerda e direita também trocam o tema', (tester) async {
    await montar(tester, const HeisucaTvSettingsScreen());
    await tecla(tester, LogicalKeyboardKey.arrowDown, 5);
    expect(nomeComFoco(), 'Tema');
    expect(naLinha('Tema', 'Glicínia'), findsOneWidget);
    await tecla(tester, LogicalKeyboardKey.arrowRight);
    expect(naLinha('Tema', 'OLED'), findsOneWidget);
    expect(ajustes().read(settings.SettingsService.themeMode), settings.ThemeMode.sumi);
    await tecla(tester, LogicalKeyboardKey.arrowLeft);
    expect(naLinha('Tema', 'Glicínia'), findsOneWidget);
  });

  for (final letra in [1.0, 2.0]) {
    testWidgets('Ajustes 960×540, letra $letra: o foco não muda o tamanho das linhas', (tester) async {
      await montar(tester, const HeisucaTvSettingsScreen(), letra: letra);
      final audio = caixaDe(tester, 'Áudio padrão').size;
      final legenda = caixaDe(tester, 'Legenda padrão').size;
      expect(audio.width, closeTo(legenda.width, 0.01));
      await tecla(tester, LogicalKeyboardKey.arrowDown);
      expect(nomeComFoco(), 'Legenda padrão');
      expect(caixaDe(tester, 'Áudio padrão').size, audio);
      expect(caixaDe(tester, 'Legenda padrão').size, legenda);
    });

    testWidgets('Ajustes 960×540, letra $letra: Sair com foco fica acima de todo o degradê', (tester) async {
      await montar(tester, const HeisucaTvSettingsScreen(), letra: letra);
      await proximo(tester, itens.length - 1);
      expect(nomeComFoco(), 'Sair');
      final lista = tester.getRect(find.byType(HeisucaTvBordasSuaves));
      final linha = tester.getRect(find.byKey(const ValueKey('tv-ajuste-Sair')));
      const escalaDaTelaDeReferencia = 0.5;
      final fimLegivel = lista.bottom - HeisucaBase.espaco8 * escalaDaTelaDeReferencia;
      expect(
        linha.bottom,
        lessThanOrEqualTo(fimLegivel + 0.01),
        reason: 'nenhuma parte da última linha pode entrar no degradê',
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Ajustes da TV: o foco não muda o espaçamento nem leva linha para fora da margem segura', (tester) async {
    await montar(tester, const HeisucaTvSettingsScreen());

    // 1ª entrada: o foco já está no 1º item, e ele cabe inteiro.
    expect(nomeComFoco(), 'Áudio padrão');
    dentroDaAreaSegura(tester, '1ª entrada');

    // Andar e escolher não mexem no desenho das outras linhas: antes, a borda de foco mais grossa empurrava as de baixo.
    final antes = visiveis(tester);
    await tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(nomeComFoco(), 'Legenda padrão');
    expect(visiveis(tester), antes, reason: 'a linha com foco mudou o espaçamento das outras');
    await tecla(tester, LogicalKeyboardKey.enter);
    expect(visiveis(tester), antes, reason: 'escolher uma opção mexeu no espaçamento');
    await tecla(tester, LogicalKeyboardKey.arrowUp);

    // Descendo até o fim, cada item com foco aparece inteiro, dentro da margem segura (Atualizações inclusive).
    final vistos = <String>{};
    for (var i = 0; i < itens.length; i++) {
      final nome = nomeComFoco();
      if (nome != null) vistos.add(nome);
      dentroDaAreaSegura(tester, 'foco em $nome');
      await proximo(tester);
    }
    expect(vistos, containsAll(['Atualizações', 'Sobre', 'Sair']));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ajustes da TV com letra em 200%: nenhum texto cortado e nada fora da margem segura', (tester) async {
    await montar(tester, const HeisucaTvSettingsScreen(), letra: 2);
    expect(tester.takeException(), isNull, reason: 'estouro de layout');
    for (var i = 0; i < itens.length; i++) {
      final nome = nomeComFoco()!;
      dentroDaAreaSegura(tester, '200 %, foco em $nome');
      final linha = tester.getRect(find.byKey(ValueKey('tv-ajuste-$nome')));
      for (final texto in tester.widgetList<Text>(
        find.descendant(of: find.byKey(ValueKey('tv-ajuste-$nome')), matching: find.byType(Text)),
      )) {
        final caixa = tester.getRect(find.byWidget(texto));
        expect(
          linha.contains(caixa.topLeft) && linha.contains(caixa.bottomRight - const Offset(0.01, 0.01)),
          isTrue,
          reason: '"${texto.data}" sai da linha "$nome"',
        );
      }
      await proximo(tester);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Atualizações na TV: título, botões e lista dentro da margem segura, numa coluna central', (
    tester,
  ) async {
    await tester.runAsync(atualizacoes.iniciar);
    await montar(tester, UpdateSettingsScreen(controlador: atualizacoes));
    final titulo = tester.getRect(find.text('Atualizações'));
    expect(areaSegura.contains(titulo.topLeft), isTrue, reason: 'título fora da margem segura: $titulo');
    final lista = tester.getRect(find.byType(Scrollable).first);
    expect(lista.left, greaterThanOrEqualTo(areaSegura.left), reason: 'lista encosta na esquerda: $lista');
    expect(lista.right, lessThanOrEqualTo(areaSegura.right), reason: 'lista encosta na direita: $lista');
    expect(lista.bottom, lessThanOrEqualTo(areaSegura.bottom), reason: 'lista passa da margem de baixo: $lista');
    expect(lista.width, lessThanOrEqualTo(900), reason: 'coluna larga demais para a TV: $lista');

    // Descendo pelo controle remoto até o Voltar, cada botão com foco aparece inteiro.
    for (var i = 0; i < 4; i++) {
      final foco = FocusManager.instance.primaryFocus!.context!.findRenderObject()! as RenderBox;
      final caixa = foco.localToGlobal(Offset.zero) & foco.size;
      expect(
        lista.contains(caixa.topLeft) && lista.contains(caixa.bottomRight - const Offset(0.01, 0.01)),
        isTrue,
        reason: 'item com foco cortado: $caixa (lista $lista)',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });
}
