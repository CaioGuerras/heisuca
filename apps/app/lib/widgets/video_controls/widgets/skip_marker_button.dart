import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:material_symbols_icons/symbols.dart';

import '../../../design/movimento.dart';
import '../../../design/tema.dart';
import '../../../focus/focusable_wrapper.dart';
import '../../../heisuca/tv/heisuca_tv_pecas.dart' show fundoDeBotaoTv, letraDeBotaoTv;
import '../../../i18n/strings.g.dart';
import '../../../media/media_source_info.dart';
import '../../../theme/mono_tokens.dart';
import '../../../utils/platform_detector.dart';
import '../../app_icon.dart';

class SkipMarkerButton extends StatelessWidget {
  final MediaMarker marker;
  final Duration playerDuration;
  final bool hasNextEpisode;
  final bool isAutoSkipActive;
  final bool shouldShowAutoSkip;
  final int autoSkipDelay;
  final double autoSkipProgress;
  final FocusNode focusNode;
  final VoidCallback onActivate;
  final VoidCallback onFocusDown;

  const SkipMarkerButton({
    super.key,
    required this.marker,
    required this.playerDuration,
    required this.hasNextEpisode,
    required this.isAutoSkipActive,
    required this.shouldShowAutoSkip,
    required this.autoSkipDelay,
    required this.autoSkipProgress,
    required this.focusNode,
    required this.onActivate,
    required this.onFocusDown,
  });

  @override
  Widget build(BuildContext context) {
    final isCredits = marker.isCredits;
    final creditsAtEnd =
        isCredits && playerDuration > Duration.zero && (playerDuration - marker.endTime).inMilliseconds <= 1000;
    final showNextEpisode = creditsAtEnd && hasNextEpisode;
    String baseButtonText;
    if (showNextEpisode) {
      baseButtonText = t.videoControls.nextEpisode;
    } else if (isCredits) {
      baseButtonText = t.videoControls.skipCredits;
    } else {
      baseButtonText = t.videoControls.skipIntro;
    }

    final remainingSeconds = isAutoSkipActive && shouldShowAutoSkip
        ? (autoSkipDelay - (autoSkipProgress * autoSkipDelay)).ceil().clamp(0, autoSkipDelay)
        : 0;

    final showAutoSkipCountdown = isAutoSkipActive && shouldShowAutoSkip;
    final buttonText = showAutoSkipCountdown && remainingSeconds > 0
        ? '$baseButtonText ($remainingSeconds)'
        : baseButtonText;
    final buttonIcon = showNextEpisode ? Symbols.skip_next_rounded : Symbols.fast_forward_rounded;

    if (PlatformDetector.isTV()) {
      return FocusableWrapper(
        focusNode: focusNode,
        onSelect: _activate,
        // A pílula mostra o foco sozinha: nem anel, nem aumento.
        delegateFocusBorder: true,
        disableScale: true,
        autoScroll: false,
        onKeyEvent: _aoTeclar,
        child: _pilulaDaTv(buttonText, buttonIcon, showAutoSkipCountdown ? autoSkipProgress : 0),
      );
    }

    return FocusableWrapper(
      focusNode: focusNode,
      onSelect: _activate,
      borderRadius: tokens(context).radiusSm,
      useBackgroundFocus: true,
      autoScroll: false,
      onKeyEvent: _aoTeclar,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _activate,
          borderRadius: BorderRadius.circular(tokens(context).radiusSm),
          child: Stack(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(tokens(context).radiusSm),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 2)),
                  ],
                ),
                child: Row(
                  mainAxisSize: .min,
                  children: [
                    Text(
                      buttonText,
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 8),
                    AppIcon(buttonIcon, fill: 1, color: Colors.black, size: 20),
                  ],
                ),
              ),
              if (isAutoSkipActive && shouldShowAutoSkip)
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(tokens(context).radiusSm),
                    child: Row(
                      children: [
                        Expanded(
                          flex: (autoSkipProgress * 100).round(),
                          child: Container(
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(tokens(context).radiusSm),
                            ),
                          ),
                        ),
                        Expanded(
                          flex: ((1.0 - autoSkipProgress) * 100).round(),
                          child: Container(decoration: const BoxDecoration(color: Colors.transparent)),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// O mesmo desenho dos botões da TV, nas medidas do player: véu sem foco, branco com letra escura em foco.
  Widget _pilulaDaTv(String texto, IconData icone, double andamento) {
    return ListenableBuilder(
      listenable: focusNode,
      builder: (context, _) {
        final tema = TemaHeisuca.sobreVideo(context);
        final foco = focusNode.hasFocus;
        final letra = letraDeBotaoTv(
          tema,
          foco: foco,
        ).copyWith(fontSize: 20, fontFeatures: const [FontFeature.tabularFigures()]);
        final raio = BorderRadius.circular(25);
        return Semantics(
          button: true,
          child: GestureDetector(
            onTap: _activate,
            child: AnimatedContainer(
              duration: Movimento.tempo(context, Movimento.toque),
              curve: Movimento.entra,
              height: 50,
              decoration: BoxDecoration(
                color: fundoDeBotaoTv(tema, foco: foco),
                borderRadius: raio,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // O tempo que falta para pular sozinho enche a pílula, atrás da letra.
                  if (andamento > 0)
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: raio,
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: andamento.clamp(0.0, 1.0),
                          child: ColoredBox(color: letra.color!.withValues(alpha: 0.14)),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(
                      mainAxisSize: .min,
                      children: [
                        Text(texto, style: letra),
                        const SizedBox(width: 10),
                        AppIcon(icone, fill: 1, color: letra.color, size: 24),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  KeyEventResult _aoTeclar(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.arrowDown) {
      onFocusDown();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _activate() => onActivate();
}
