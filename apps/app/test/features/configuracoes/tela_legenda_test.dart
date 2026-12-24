import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_config_itens.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/features/configuracoes/tela_legenda.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/media/account_preferences.dart';
import 'package:heisuca/media/account_preferences_source.dart';
import 'package:heisuca/screens/settings/subtitle_styling_screen.dart';
import 'package:heisuca/services/settings_service.dart';
import 'package:heisuca/utils/platform_detector.dart';

import '../../test_helpers/cgflix_config_harness.dart';

class _Conta implements AccountPreferencesSource {
  _Conta(this.idioma);

  final String idioma;

  @override
  AccountPreferencesCapabilities get capabilities => AccountPreferencesCapabilities.jellyfin;

  @override
  Future<AccountPreferences> read() async => AccountPreferences(preferredSubtitleLanguage: idioma);

  @override
  Future<AccountPreferences> write(AccountPreferencesPatch patch, {void Function()? checkCurrent}) => read();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  prepararConfiguracoes();
  setUpAll(() => LocaleSettings.setLocale(AppLocale.pt));
  setUp(() => LocaleSettings.setLocaleSync(AppLocale.pt));
  tearDown(() => LocaleSettings.setLocaleSync(AppLocale.en));

  SettingsService ajustes() => SettingsService.instance;

  Future<void> abrir(
    WidgetTester tester, {
    Size tamanho = const Size(412, 914),
    Widget tela = const TelaLegenda(),
    String? idioma,
    double letra = 1,
  }) => montarConfiguracoes(
    tester,
    CgflixThemeVariant.isis,
    letra,
    tela,
    tamanho: tamanho,
    fonte: idioma == null ? null : _Conta(idioma),
  );

  Finder chave(String nome) => find.byKey(ValueKey(nome));

  Future<void> tocar(WidgetTester tester, String nome) async {
    await tester.ensureVisible(chave(nome));
    await tester.tap(chave(nome));
    await tester.pump(const Duration(milliseconds: 200));
  }

  /// A letra da prévia, que é o texto de cima quando há contorno.
  TextStyle letraDaPrevia(WidgetTester tester, [String frase = 'O que dá sentido à vida?']) =>
      tester.widgetList<Text>(find.text(frase)).last.style!;

  testWidgets('a cor muda na prévia e fica guardada', (tester) async {
    await abrir(tester);
    await tocar(tester, 'cor-#F3DE7A');
    expect(ajustes().read(SettingsService.subtitleTextColor), '#F3DE7A');
    expect(letraDaPrevia(tester).color, const Color(0xFFF3DE7A));
    expect(find.text('Amarelo'), findsOneWidget);
  });

  testWidgets('a barra muda o tamanho na prévia, na proporção do player', (tester) async {
    await abrir(tester);
    expect(find.text('Médio'), findsOneWidget);
    expect(letraDaPrevia(tester).fontSize, closeTo(38 * 412 / 720, 0.01));

    await tester.drag(find.byType(Slider), const Offset(400, 0));
    await tester.pump(const Duration(milliseconds: 200));
    expect(ajustes().read(SettingsService.subtitleFontSize), 60);
    expect(letraDaPrevia(tester).fontSize, closeTo(60 * 412 / 720, 0.01));
    expect(find.text('Muito grande'), findsOneWidget);
  });

  testWidgets('a letra grande do aparelho não engana a prévia', (tester) async {
    await abrir(tester, letra: 1.3);
    final contexto = tester.element(find.text('O que dá sentido à vida?').last);
    expect(MediaQuery.textScalerOf(contexto).scale(10), 10);
  });

  testWidgets('sombra, caixa e nenhum gravam a borda e a opacidade', (tester) async {
    await abrir(tester);
    (int, int) guardado() =>
        (ajustes().read(SettingsService.subtitleBorderSize), ajustes().read(SettingsService.subtitleBackgroundOpacity));
    expect(guardado(), (3, 0));

    await tocar(tester, 'fundo-caixa');
    expect(guardado(), (3, 75));
    await tocar(tester, 'fundo-nenhum');
    expect(guardado(), (0, 0));
    expect(find.text('O que dá sentido à vida?'), findsOneWidget, reason: 'sem contorno, a frase é desenhada uma vez');
    await tocar(tester, 'fundo-sombra');
    expect(guardado(), (3, 0));
  });

  testWidgets('tocar de novo no que já está não desfaz o ajuste fino', (tester) async {
    await abrir(tester);
    await ajustes().write(SettingsService.subtitleBorderSize, 5);
    await ajustes().write(SettingsService.subtitleBackgroundOpacity, 40);
    await tester.pump(const Duration(milliseconds: 200));

    await tocar(tester, 'fundo-caixa');
    expect(ajustes().read(SettingsService.subtitleBackgroundOpacity), 40);
    await tocar(tester, 'fundo-sombra');
    expect(ajustes().read(SettingsService.subtitleBorderSize), 5);
  });

  testWidgets('cor e tamanho de fora da lista aparecem e não mudam sozinhos', (tester) async {
    await abrir(tester);
    await ajustes().write(SettingsService.subtitleTextColor, '#FF00FF');
    await ajustes().write(SettingsService.subtitleFontSize, 96);
    await tester.pump(const Duration(milliseconds: 200));
    expect(chave('cor-#FF00FF'), findsOneWidget);
    expect(find.text('Personalizada'), findsOneWidget);
    expect(ajustes().read(SettingsService.subtitleFontSize), 96);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a prévia fala o idioma da conta', (tester) async {
    await abrir(tester, idioma: 'jpn');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('人生に意味を与えるものは何か'), findsWidgets);
    expect(find.text('Japonês'), findsOneWidget);
  });

  testWidgets('"Mais ajustes" abre o ajuste fino', (tester) async {
    await abrir(tester);
    await tester.ensureVisible(find.text('Mais ajustes'));
    await tester.tap(find.text('Mais ajustes'));
    await tester.pumpAndSettle();
    expect(find.byType(SubtitleStylingScreen), findsOneWidget);
  });

  testWidgets('deitado, a prévia vai para o lado e os controles rolam', (tester) async {
    await abrir(tester, tamanho: const Size(914, 412));
    expect(tester.getTopLeft(find.text('Tamanho')).dx, greaterThan(457));
    await tocar(tester, 'fundo-caixa');
    expect(ajustes().read(SettingsService.subtitleBackgroundOpacity), 75);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quem usa leitor de tela ouve o nome e o estado de cada controle', (tester) async {
    final semantica = tester.ensureSemantics();
    await abrir(tester);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Prévia da legenda')),
      isSemantics(value: 'O que dá sentido à vida?'),
    );
    expect(
      tester.getSemantics(chave('cor-#FFFFFF')),
      isSemantics(label: 'Cor branco', isSelected: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(chave('fundo-caixa')),
      isSemantics(label: 'Fundo caixa', isSelected: false, hasTapAction: true),
    );
    expect(tester.getSemantics(find.byType(Slider)), isSemantics(label: 'Tamanho', value: 'Médio, 38', isSlider: true));
    semantica.dispose();
  });

  testWidgets('na TV a linha continua levando à tela de antes', (tester) async {
    TvDetectionService.debugSetTvOverride(true);
    addTearDown(() => TvDetectionService.debugSetTvOverride(null));
    await abrir(
      tester,
      tamanho: const Size(960, 540),
      tela: const Scaffold(body: CgflixSubtitleStyleTile()),
    );
    await tester.tap(find.byType(CgflixSubtitleStyleTile));
    await tester.pumpAndSettle();
    expect(find.byType(SubtitleStylingScreen), findsOneWidget);
    expect(find.byType(TelaLegenda), findsNothing);
  });
}
