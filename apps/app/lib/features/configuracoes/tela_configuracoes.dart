import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../cgflix/cgflix_config_itens.dart';
import '../../cgflix/cgflix_theme_picker.dart';
import '../../design/componentes/grupo_de_linhas.dart';
import '../../design/componentes/painel_de_escolha.dart';
import '../../heisuca/heisuca_device_status.dart';
import '../../heisuca/heisuca_motion.dart';
import '../../heisuca/services/heisuca_device_service.dart';
import '../../media/account_preferences.dart';
import '../../models/transcode_quality_preset.dart';
import '../../providers/multi_server_provider.dart';
import '../../screens/settings/playback_settings_screen.dart';
import '../../screens/settings/settings_screen.dart';
import '../../services/device_performance.dart';
import '../../services/settings_mutation_service.dart';
import '../../services/settings_service.dart';
import '../../utils/dialogs.dart';
import '../../utils/quality_preset_labels.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import 'linha_de_idioma.dart';
import 'tela_legenda.dart';

/// As Configurações do celular: uma página só, com o que se mexe no dia a dia à vista e o técnico
/// atrás de uma linha no fim. A TV e o computador seguem com a `HeisucaSettingsScreen`.
class TelaConfiguracoes extends StatelessWidget {
  const TelaConfiguracoes({super.key});

  /// O que "Voltar ao recomendado" desfaz: as escolhas desta página e as de "Vídeo e som avançados" que
  /// podem estragar a reprodução. Conta, servidores, tema e aparência da legenda ficam.
  static const recomendadas = <Pref<Object?>>[
    SettingsService.defaultQualityPreset,
    SettingsService.cellularQualityPreset,
    SettingsService.skipIntroMode,
    SettingsService.autoPlayNextEpisode,
    SettingsService.heisucaPreferPortugueseAudio,
    SettingsService.downloadOnWifiOnly,
    SettingsService.autoRemoveWatchedDownloads,
    SettingsService.enableHardwareDecoding,
    SettingsService.matchContentFrameRate,
    SettingsService.playbackBufferTier,
  ];

  @override
  Widget build(BuildContext context) {
    final servidores = context.select<MultiServerProvider?, int>((s) => s?.expectedServerIds.length ?? 0);
    return SettingsPage(
      title: const Text('Configurações'),
      children: [
        GrupoDeLinhas(
          titulo: 'Ao assistir',
          linhas: [
            const _Qualidade(),
            const _QualidadeNosDadosMoveis(),
            SettingValueBuilder<SkipMarkerMode>(
              pref: SettingsService.skipIntroMode,
              builder: (context, modo, _) => LinhaDeChave(
                titulo: 'Pular a abertura',
                detalhe: modo == SkipMarkerMode.auto ? null : 'Desligado, aparece um botão para pular.',
                ligado: modo == SkipMarkerMode.auto,
                aoMudar: (ligar) => _gravar(
                  context,
                  SettingsService.skipIntroMode,
                  ligar ? SkipMarkerMode.auto : SkipMarkerMode.button,
                ),
              ),
            ),
            const _Chave(SettingsService.autoPlayNextEpisode, 'Tocar o próximo episódio'),
            LinhaQueAbre(
              titulo: 'Gestos e mais opções',
              aoTocar: () => _abrir(context, const PlaybackSettingsScreen()),
            ),
          ],
        ),
        GrupoDeLinhas(
          titulo: 'Som e legenda',
          linhas: [
            const LinhaDeIdioma(AccountPreferenceKey.preferredAudioLanguage),
            const LinhaDeIdioma(AccountPreferenceKey.preferredSubtitleLanguage),
            LinhaQueAbre(titulo: 'Aparência da legenda', aoTocar: () => _abrir(context, const TelaLegenda())),
            LinhaQueAbre(
              titulo: 'Mais opções de som e legenda',
              aoTocar: () => _abrir(context, const SettingsScreen(heisucaSection: HeisucaSettingsSection.subtitles)),
            ),
          ],
        ),
        GrupoDeLinhas(
          titulo: 'Baixar',
          linhas: [
            const _Chave(SettingsService.downloadOnWifiOnly, 'Só no Wi-Fi'),
            const _Chave(SettingsService.autoRemoveWatchedDownloads, 'Apagar o que já assisti'),
            LinhaQueAbre(
              titulo: 'Onde guardar',
              aoTocar: () => _abrir(context, const SettingsScreen(heisucaSection: HeisucaSettingsSection.downloads)),
            ),
          ],
        ),
        GrupoDeLinhas(
          titulo: 'Aplicativo',
          linhas: [
            const CgflixThemeSelector(),
            const CgflixAppLanguageTile(),
            LinhaQueAbre(
              titulo: 'Servidores',
              valor: servidores == 0 ? null : '$servidores',
              aoTocar: () => _abrir(context, const SettingsScreen(heisucaSection: HeisucaSettingsSection.sources)),
            ),
            LinhaQueAbre(
              titulo: 'Vídeo e som avançados',
              aoTocar: () => _abrir(context, const PlaybackSettingsScreen(cgflixTechnical: true)),
            ),
            LinhaQueAbre(
              titulo: 'Diagnóstico e backup',
              aoTocar: () => _abrir(context, const SettingsScreen(heisucaSection: HeisucaSettingsSection.diagnostics)),
            ),
            LinhaQueAbre(titulo: 'Funções e desempenho', aoTocar: () => _funcoes(context)),
            LinhaQueAbre(titulo: 'Voltar ao recomendado', seta: false, aoTocar: () => _voltarAoRecomendado(context)),
          ],
        ),
      ],
    );
  }

  static void _abrir(BuildContext context, Widget tela) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => tela)).ignore();

  static Future<void> _funcoes(BuildContext context) async {
    final aparelho = HeisucaDeviceService.instance;
    await aparelho.initialize();
    await DevicePerformance.getInstance();
    if (!context.mounted) return;
    final ajustes = SettingsService.instance;
    await showDialog<void>(
      context: context,
      animationStyle: AnimationStyle(duration: HeisucaMotion.durationFor(context), curve: HeisucaMotion.curve),
      builder: (_) => HeisucaDeviceStatusDialog(
        profile: aparelho.profile,
        effectsPreference: switch (ajustes.read(SettingsService.visualEffects).name) {
          'full' => 'completos',
          'reduced' => 'reduzidos',
          _ => 'automática',
        },
        exoPlayer: ajustes.read(SettingsService.useExoPlayer),
        hardwareDecoding: ajustes.read(SettingsService.enableHardwareDecoding),
      ),
    );
  }

  static Future<void> _voltarAoRecomendado(BuildContext context) async {
    final sim = await showConfirmDialog(
      context,
      title: 'Voltar ao recomendado?',
      message:
          'Qualidade, abertura, próximo episódio, downloads e os ajustes de vídeo voltam ao padrão. '
          'Sua conta, os servidores, o tema e a aparência da legenda ficam como estão.',
      confirmText: 'Voltar ao recomendado',
    );
    if (!sim) return;
    try {
      for (final ajuste in recomendadas) {
        await SettingsService.instance.reset(ajuste);
      }
      // Guardar não basta: "só no Wi-Fi", por exemplo, precisa chegar a quem já está baixando.
      SettingsEffectFailure? falha;
      for (final ajuste in recomendadas) {
        if (!context.mounted) return;
        falha = await const SettingsMutationService().applyEffects(context, ajuste, rebuildRoot: false) ?? falha;
      }
      if (!context.mounted) return;
      if (falha != null) {
        showErrorSnackBar(context, falha.display);
      } else {
        showSuccessSnackBar(context, 'Tudo de volta ao recomendado');
      }
    } catch (_) {
      if (context.mounted) showErrorSnackBar(context, _naoGravou);
    }
  }
}

const _naoGravou = 'Não deu para guardar a mudança. Tente de novo.';

Future<void> _gravar<T>(BuildContext context, Pref<T> ajuste, T valor) async {
  try {
    final falha = await const SettingsMutationService().write(context, ajuste, valor);
    if (falha != null && context.mounted) showErrorSnackBar(context, falha.display);
  } catch (_) {
    if (context.mounted) showErrorSnackBar(context, _naoGravou);
  }
}

class _Chave extends StatelessWidget {
  const _Chave(this.ajuste, this.titulo);

  final Pref<bool> ajuste;
  final String titulo;

  @override
  Widget build(BuildContext context) => SettingValueBuilder<bool>(
    pref: ajuste,
    builder: (context, ligado, _) =>
        LinhaDeChave(titulo: titulo, ligado: ligado, aoMudar: (novo) => _gravar(context, ajuste, novo)),
  );
}

class _Qualidade extends StatelessWidget {
  const _Qualidade();

  @override
  Widget build(BuildContext context) => SettingValueBuilder<TranscodeQualityPreset>(
    pref: SettingsService.defaultQualityPreset,
    builder: (context, atual, _) => LinhaQueAbre(
      titulo: 'Qualidade',
      valor: qualityPresetLabel(atual),
      aoTocar: () async {
        final escolha = await escolherEmPainel<TranscodeQualityPreset>(
          context,
          titulo: 'Qualidade',
          atual: atual,
          opcoes: [
            for (final opcao in TranscodeQualityPreset.displayOrder)
              OpcaoDoPainel(
                valor: opcao,
                titulo: qualityPresetLabel(opcao),
                detalhe: opcao.isOriginal ? 'O arquivo como ele é. As outras pedem que o servidor converta.' : null,
              ),
          ],
        );
        if (escolha != null && context.mounted) {
          await _gravar(context, SettingsService.defaultQualityPreset, escolha.valor);
        }
      },
    ),
  );
}

class _QualidadeNosDadosMoveis extends StatelessWidget {
  const _QualidadeNosDadosMoveis();

  static const _igual = 'A mesma';

  @override
  Widget build(BuildContext context) => SettingValueBuilder<TranscodeQualityPreset?>(
    pref: SettingsService.cellularQualityPreset,
    builder: (context, atual, _) => LinhaQueAbre(
      titulo: 'Nos dados móveis',
      valor: atual == null ? _igual : qualityPresetLabel(atual),
      aoTocar: () async {
        final escolha = await escolherEmPainel<TranscodeQualityPreset?>(
          context,
          titulo: 'Qualidade nos dados móveis',
          atual: atual,
          opcoes: [
            const OpcaoDoPainel(valor: null, titulo: _igual, detalhe: 'Usa a qualidade de sempre, sem poupar dados.'),
            for (final opcao in TranscodeQualityPreset.displayOrder)
              OpcaoDoPainel(valor: opcao, titulo: qualityPresetLabel(opcao)),
          ],
        );
        if (escolha != null && context.mounted) {
          await _gravar(context, SettingsService.cellularQualityPreset, escolha.valor);
        }
      },
    ),
  );
}
