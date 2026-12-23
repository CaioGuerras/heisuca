import 'package:flutter/material.dart';

import '../../design/tema.dart';
import '../../design/tipo.dart';
import '../../heisuca/theme/heisuca_base.dart';
import '../../i18n/strings.g.dart';
import '../../mpv/mpv.dart';
import '../../utils/formatters.dart';
import '../../widgets/system_clock.dart';

/// Canto de cima à direita do player da TV: a hora e, embaixo, a que horas o vídeo termina.
///
/// Tamanho de sofá (24 e 20), algarismos de largura fixa. Ao vivo não há fim: só a hora.
class RelogioDoPlayerTv extends StatelessWidget {
  const RelogioDoPlayerTv({super.key, required this.player, this.aoVivo = false});

  final Player player;
  final bool aoVivo;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.sobreVideo(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        SystemClock(
          style: Tipo.titulo(tema).copyWith(fontWeight: FontWeight.w600, fontFeatures: Tipo.algarismos),
        ),
        if (!aoVivo) _TerminaAs(player: player, estilo: _apoio(tema)),
      ],
    );
  }

  static TextStyle _apoio(TemaHeisuca tema) =>
      Tipo.pequeno(tema).copyWith(fontSize: HeisucaBase.tamanhoSubtitulo, fontFeatures: Tipo.algarismos);
}

/// "Termina às 22:53", conforme a posição, a duração e a velocidade. Some quando não falta nada.
class _TerminaAs extends StatelessWidget {
  const _TerminaAs({required this.player, required this.estilo});

  final Player player;
  final TextStyle estilo;

  @override
  Widget build(BuildContext context) => StreamBuilder<Duration>(
    stream: player.streams.duration,
    initialData: player.state.duration,
    builder: (context, duracao) => StreamBuilder<double>(
      stream: player.streams.rate,
      initialData: player.state.rate,
      builder: (context, velocidade) {
        final total = duracao.data ?? Duration.zero;
        return StreamBuilder<Duration>(
          // Uma pintura por minuto que falta, não uma por posição recebida.
          stream: player.streams.position.map((posicao) => total - posicao).distinct(_mesmoMinuto),
          initialData: total - player.state.position,
          builder: (context, falta) {
            final resta = falta.data ?? Duration.zero;
            if (resta.inSeconds <= 0) return const SizedBox.shrink();
            final hora = formatFinishTime(
              resta,
              rate: velocidade.data ?? 1,
              is24Hour: MediaQuery.alwaysUse24HourFormatOf(context),
            );
            return Text(t.videoControls.endsAt(time: hora), style: estilo, maxLines: 1, softWrap: false);
          },
        );
      },
    ),
  );

  static bool _mesmoMinuto(Duration antes, Duration agora) =>
      (antes.inSeconds > 0) == (agora.inSeconds > 0) && (antes.inSeconds <= 0 || antes.inMinutes == agora.inMinutes);
}
