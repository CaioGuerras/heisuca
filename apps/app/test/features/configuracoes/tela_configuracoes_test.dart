// Configurações do celular: uma página só, com o valor de hoje ao lado de cada linha.
import 'package:background_downloader/background_downloader.dart' show RequireWiFi;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/design/componentes/grupo_de_linhas.dart';
import 'package:heisuca/features/configuracoes/tela_configuracoes.dart';
import 'package:heisuca/features/configuracoes/tela_legenda.dart';
import 'package:heisuca/heisuca/heisuca_settings_screen.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/media/account_preferences.dart';
import 'package:heisuca/media/account_preferences_source.dart';
import 'package:heisuca/media/account_preferences_target.dart';
import 'package:heisuca/media/account_ref.dart';
import 'package:heisuca/media/media_backend.dart';
import 'package:heisuca/models/transcode_quality_preset.dart';
import 'package:heisuca/navigation/settings_shortcut.dart';
import 'package:heisuca/screens/settings/account_preferences_screen.dart';
import 'package:heisuca/screens/settings/playback_settings_screen.dart';
import 'package:heisuca/screens/settings/settings_screen.dart';
import 'package:heisuca/services/settings_service.dart';
import 'package:heisuca/utils/platform_detector.dart';
import 'package:heisuca/widgets/setting_tile.dart';

import '../../test_helpers/cgflix_config_harness.dart';

/// Conta que guarda o que recebe, ou que recusa.
class _Conta implements AccountPreferencesSource {
  _Conta({this.audio = 'por'});

  String? audio;
  String? legenda = 'por';
  bool recusar = false;
  final pedidos = <AccountPreferencesPatch>[];

  @override
  AccountPreferencesCapabilities get capabilities => AccountPreferencesCapabilities.jellyfin;

  @override
  Future<AccountPreferences> read() async =>
      AccountPreferences(preferredAudioLanguage: audio, preferredSubtitleLanguage: legenda);

  @override
  Future<AccountPreferences> write(AccountPreferencesPatch patch, {void Function()? checkCurrent}) async {
    if (recusar) throw StateError('sem rede');
    pedidos.add(patch);
    if (patch.contains(AccountPreferenceKey.preferredAudioLanguage)) {
      audio = patch.languageAt(AccountPreferenceKey.preferredAudioLanguage);
    }
    if (patch.contains(AccountPreferenceKey.preferredSubtitleLanguage)) {
      legenda = patch.languageAt(AccountPreferenceKey.preferredSubtitleLanguage);
    }
    return read();
  }
}

const _outraConta = AccountPreferenceTarget(
  ref: AccountRef.mediaBrowser(backend: MediaBackend.jellyfin, connectionId: 'srv-2/user-2'),
  label: 'Sala',
  subtitle: 'ana',
  isDefaultConnection: false,
);

void main() {
  prepararConfiguracoes();
  setUpAll(() => LocaleSettings.setLocale(AppLocale.pt));
  setUp(() => LocaleSettings.setLocaleSync(AppLocale.pt));
  tearDown(() => LocaleSettings.setLocaleSync(AppLocale.en));

  Future<void> abrir(
    WidgetTester tester, {
    AccountPreferencesSource? conta,
    List<AccountPreferenceTarget> alvos = const [configAlvo],
    Widget tela = const TelaConfiguracoes(),
    Future<bool> Function(RequireWiFi)? politicaDeWiFi,
    Size? tamanho,
  }) => montarConfiguracoes(
    tester,
    CgflixThemeVariant.heitor,
    1,
    tela,
    fonte: conta,
    alvos: alvos,
    politicaDeWiFi: politicaDeWiFi,
    tamanho: tamanho,
  );

  Finder linha(String titulo) => find.byWidgetPredicate(
    (w) => (w is LinhaQueAbre && w.titulo == titulo) || (w is LinhaDeChave && w.titulo == titulo),
  );
  String? valor(WidgetTester tester, String titulo) => tester.widget<LinhaQueAbre>(linha(titulo)).valor;
  bool ligada(WidgetTester tester, String titulo) => tester.widget<LinhaDeChave>(linha(titulo)).ligado;

  Future<void> tocar(WidgetTester tester, Finder onde) async {
    await tester.ensureVisible(onde);
    await tester.tap(onde);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  /// No painel aberto por cima da página, o último texto igual é o do painel.
  Future<void> escolher(WidgetTester tester, String opcao) => tocar(tester, find.text(opcao).last);

  testWidgets('os quatro grupos, na ordem de quem usa', (tester) async {
    await abrir(tester);
    double y(String titulo) => tester.getTopLeft(find.text(titulo)).dy;
    final alturas = ['Ao assistir', 'Som e legenda', 'Baixar', 'Aplicativo'].map(y).toList();
    expect(alturas, [...alturas]..sort());
    expect(find.text('Geral'), findsNothing);
    expect(find.text('Avançado'), findsNothing);
  });

  testWidgets('cada chave grava e mostra o novo estado', (tester) async {
    await abrir(tester);
    final ajustes = SettingsService.instance;
    for (final (titulo, ajuste) in [
      ('Tocar o próximo episódio', SettingsService.autoPlayNextEpisode),
      ('Só no Wi-Fi', SettingsService.downloadOnWifiOnly),
      ('Apagar o que já assisti', SettingsService.autoRemoveWatchedDownloads),
    ]) {
      final antes = ajustes.read(ajuste);
      expect(ligada(tester, titulo), antes);
      await tocar(tester, linha(titulo));
      expect(ajustes.read(ajuste), !antes, reason: titulo);
      expect(ligada(tester, titulo), !antes, reason: titulo);
    }
  });

  testWidgets('pular a abertura desligado vira botão, e a linha diz isso', (tester) async {
    await abrir(tester);
    final ajustes = SettingsService.instance;
    await ajustes.write(SettingsService.skipIntroMode, SkipMarkerMode.auto);
    await tester.pump();
    expect(ligada(tester, 'Pular a abertura'), isTrue);
    expect(find.text('Desligado, aparece um botão para pular.'), findsNothing);
    await tocar(tester, linha('Pular a abertura'));
    expect(ajustes.read(SettingsService.skipIntroMode), SkipMarkerMode.button);
    expect(find.text('Desligado, aparece um botão para pular.'), findsOneWidget);
  });

  testWidgets('qualidade: escolher no painel grava; nos dados móveis dá para voltar à mesma', (tester) async {
    await abrir(tester);
    final ajustes = SettingsService.instance;
    final alvo = TranscodeQualityPreset.displayOrder.last;

    await tocar(tester, linha('Nos dados móveis'));
    expect(find.text('Qualidade nos dados móveis'), findsOneWidget);
    await tocar(tester, find.byType(InkWell).last);
    expect(ajustes.read(SettingsService.cellularQualityPreset), alvo);
    expect(valor(tester, 'Nos dados móveis'), isNot('A mesma'));

    await tocar(tester, linha('Nos dados móveis'));
    await escolher(tester, 'A mesma');
    expect(ajustes.read(SettingsService.cellularQualityPreset), isNull);
    expect(valor(tester, 'Nos dados móveis'), 'A mesma');

    await tocar(tester, linha('Qualidade'));
    await tocar(tester, find.byType(InkWell).last);
    expect(ajustes.read(SettingsService.defaultQualityPreset), alvo);
  });

  testWidgets('fechar o painel sem escolher não muda nada', (tester) async {
    await abrir(tester);
    final ajustes = SettingsService.instance;
    await ajustes.write(SettingsService.cellularQualityPreset, TranscodeQualityPreset.displayOrder.last);
    await tester.pump();
    await tocar(tester, linha('Nos dados móveis'));
    await tester.tapAt(const Offset(200, 10));
    await tester.pumpAndSettle();
    expect(ajustes.read(SettingsService.cellularQualityPreset), TranscodeQualityPreset.displayOrder.last);
  });

  group('idioma', () {
    testWidgets('com uma conta, mostra o da conta e grava nela', (tester) async {
      final conta = _Conta();
      await abrir(tester, conta: conta);
      expect(valor(tester, 'Áudio'), 'Português');
      expect(valor(tester, 'Legenda'), 'Português');

      await tocar(tester, linha('Áudio'));
      await escolher(tester, 'Japonês');
      expect(conta.audio, 'ja');
      expect(valor(tester, 'Áudio'), 'Japonês');
      expect(conta.pedidos.single.keys, [AccountPreferenceKey.preferredAudioLanguage]);
    });

    testWidgets('som original do título limpa a escolha da conta', (tester) async {
      final conta = _Conta();
      await abrir(tester, conta: conta);
      await tocar(tester, linha('Áudio'));
      await escolher(tester, 'Original do título');
      expect(conta.audio, isNull);
      expect(valor(tester, 'Áudio'), 'Original do título');
    });

    testWidgets('a preferência antiga por português aparece e sai ao trocar', (tester) async {
      final conta = _Conta(audio: null);
      await SettingsService.instance.write(SettingsService.heisucaPreferPortugueseAudio, true);
      await abrir(tester, conta: conta);
      expect(valor(tester, 'Áudio'), 'Português');
      await tocar(tester, linha('Áudio'));
      await escolher(tester, 'Inglês');
      expect(SettingsService.instance.read(SettingsService.heisucaPreferPortugueseAudio), isFalse);
      expect(conta.audio, 'en');
      expect(valor(tester, 'Áudio'), 'Inglês');
    });

    testWidgets('se o servidor recusa, avisa e fica como estava', (tester) async {
      final conta = _Conta()..recusar = true;
      await abrir(tester, conta: conta);
      await tocar(tester, linha('Legenda'));
      await escolher(tester, 'Inglês');
      expect(find.text('Não deu para guardar o idioma na sua conta. Tente de novo.'), findsOneWidget);
      expect(valor(tester, 'Legenda'), 'Português');
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    testWidgets('sem conta, sobra o áudio deste aparelho', (tester) async {
      await abrir(tester, alvos: const []);
      expect(linha('Legenda'), findsNothing);
      expect(valor(tester, 'Áudio'), 'Original do título');
      await tocar(tester, linha('Áudio'));
      await escolher(tester, 'Português');
      expect(SettingsService.instance.read(SettingsService.heisucaPreferPortugueseAudio), isTrue);
      expect(valor(tester, 'Áudio'), 'Português');
    });

    testWidgets('com duas contas, abre a página que separa cada uma', (tester) async {
      await abrir(tester, conta: _Conta(), alvos: const [configAlvo, _outraConta]);
      await tocar(tester, linha('Áudio'));
      expect(find.byType(AccountPreferencesScreen), findsOneWidget);
    });
  });

  testWidgets('voltar ao recomendado pergunta antes e só mexe no que promete', (tester) async {
    final politicas = <RequireWiFi>[];
    await abrir(
      tester,
      politicaDeWiFi: (politica) async {
        politicas.add(politica);
        return true;
      },
    );
    final ajustes = SettingsService.instance;
    final padrao = ajustes.read(SettingsService.downloadOnWifiOnly);
    await ajustes.write(SettingsService.downloadOnWifiOnly, !padrao);
    await ajustes.write(SettingsService.subtitleFontSize, 61);
    await tester.pump();

    await tocar(tester, linha('Voltar ao recomendado'));
    expect(find.text('Voltar ao recomendado?'), findsOneWidget);
    expect(ajustes.read(SettingsService.downloadOnWifiOnly), !padrao);
    await escolher(tester, 'Voltar ao recomendado');
    await tester.pump(const Duration(milliseconds: 300));
    expect(ajustes.read(SettingsService.downloadOnWifiOnly), padrao);
    expect(ajustes.read(SettingsService.subtitleFontSize), 61);
    expect(find.text('Tudo de volta ao recomendado'), findsOneWidget);
    // Quem já está baixando precisa saber da regra nova, não só o que está guardado.
    expect(politicas, [padrao ? RequireWiFi.forAllTasks : RequireWiFi.forNoTasks]);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('com uma conta só, as preferências dela continuam ao alcance', (tester) async {
    await abrir(tester, conta: _Conta());
    await tocar(tester, linha('Mais opções de som e legenda'));
    await tocar(tester, find.text('Preferências da conta'));
    expect(find.byType(AccountPreferencesScreen), findsOneWidget);
  });

  group('estilo da legenda de anime', () {
    const avancado = PlaybackSettingsScreen(cgflixTechnical: true);
    const titulo = 'Estilo da legenda de anime';

    // Alta o bastante para a página inteira ser montada: o que está fora da tela não existe no teste.
    Future<void> abrirInteira(WidgetTester tester) async {
      await abrir(tester, tela: avancado, tamanho: const Size(412, 4000));
      expect(find.text(t.settings.musicQualityTitle), findsOneWidget);
    }

    testWidgets('fica em "Vídeo e som avançados", e não em "Som e legenda"', (tester) async {
      await abrir(tester, tela: const SettingsScreen(heisucaSection: HeisucaSettingsSection.subtitles));
      expect(find.text('Preferir áudio em português'), findsOneWidget);
      expect(find.text(titulo), findsNothing);
      expect(find.text(t.subtitlingStyling.assOverride), findsNothing);

      await abrirInteira(tester);
      expect(find.text(titulo), findsOneWidget);
    });

    testWidgets('o padrão diz "Original", e nenhuma opção é "Não" ou "Sim"', (tester) async {
      await abrirInteira(tester);
      final linhaDoEstilo = find.ancestor(of: find.text(titulo), matching: find.byType(SettingValueTile));
      expect(find.descendant(of: linhaDoEstilo, matching: find.text('Original')), findsOneWidget);

      await tocar(tester, find.text(titulo));
      expect(find.textContaining('Recomendado.'), findsOneWidget);
      expect(find.text('Original, na minha altura'), findsOneWidget);
      expect(find.text(t.common.no), findsNothing);
      expect(find.text(t.common.yes), findsNothing);

      await escolher(tester, 'Só o texto');
      expect(SettingsService.instance.read(SettingsService.subAssOverride), SubAssOverride.strip);
    });

    // O app nunca manda o `sub-scale` ao mpv: sem isso, "ajustar o tamanho" não ajusta nada.
    testWidgets('a opção que depende do mpv.conf só aparece para quem já a usa', (tester) async {
      const doMpv = 'Original, no tamanho do mpv';
      await abrirInteira(tester);
      await tocar(tester, find.text(titulo));
      expect(find.text(doMpv), findsNothing);

      await SettingsService.instance.write(SettingsService.subAssOverride, SubAssOverride.scale);
      await abrirInteira(tester);
      await tocar(tester, find.text(titulo));
      expect(find.text(doMpv), findsNWidgets(2));
    });

    testWidgets('na TV, nada muda de lugar', (tester) async {
      TvDetectionService.debugSetAppleTVOverride(true);
      await abrirInteira(tester);
      expect(find.text(titulo), findsNothing);
    });
  });

  group('cada linha leva à sua página', () {
    for (final (titulo, confere) in <(String, bool Function(Widget))>[
      ('Gestos e mais opções', (w) => w is PlaybackSettingsScreen && !w.cgflixTechnical),
      ('Vídeo e som avançados', (w) => w is PlaybackSettingsScreen && w.cgflixTechnical),
      ('Aparência da legenda', (w) => w is TelaLegenda),
      (
        'Mais opções de som e legenda',
        (w) => w is SettingsScreen && w.heisucaSection == HeisucaSettingsSection.subtitles,
      ),
      ('Onde guardar', (w) => w is SettingsScreen && w.heisucaSection == HeisucaSettingsSection.downloads),
      ('Diagnóstico e backup', (w) => w is SettingsScreen && w.heisucaSection == HeisucaSettingsSection.diagnostics),
      ('Servidores', (w) => w is SettingsScreen && w.heisucaSection == HeisucaSettingsSection.sources),
    ]) {
      testWidgets(titulo, (tester) async {
        await abrir(tester);
        await tocar(tester, linha(titulo));
        expect(find.byWidgetPredicate(confere), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('uma página só de Configurações', () {
    testWidgets('no celular, a entrada da Você abre a nova', (tester) async {
      await abrir(tester, tela: const HeisucaSettingsScreen());
      expect(find.byType(TelaConfiguracoes), findsOneWidget);
    });

    testWidgets('no celular, o atalho também', (tester) async {
      await abrir(
        tester,
        tela: Builder(
          builder: (c) => TextButton(onPressed: () => Navigator.push(c, buildSettingsRoute()), child: const Text('ir')),
        ),
      );
      await tocar(tester, find.text('ir'));
      expect(find.byType(TelaConfiguracoes), findsOneWidget);
    });

    testWidgets('no computador, segue a lista completa', (tester) async {
      PlatformDetector.debugSetIsDesktopOSOverride(true);
      await abrir(
        tester,
        tela: Builder(
          builder: (c) => TextButton(onPressed: () => Navigator.push(c, buildSettingsRoute()), child: const Text('ir')),
        ),
      );
      await tocar(tester, find.text('ir'));
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byType(TelaConfiguracoes), findsNothing);
    });
  });
}
