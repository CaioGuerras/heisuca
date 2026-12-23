import 'package:flutter/material.dart';

import '../../cgflix/home/cgflix_actions.dart';
import '../../design/forma.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import '../../heisuca/heisuca_title_logo.dart';
import '../../heisuca/theme/heisuca_base.dart';
import '../../i18n/strings.g.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../utils/duracao_da_obra.dart';

/// A linha de baixo da identidade: episódio "T1:E1 · Nome"; filme "2021 · 1 h 43 min". Vazia, `null`.
String? linhaDoPlayerTv(MediaItem item) {
  final partes = item.kind == MediaKind.episode
      ? [cgflixEpisodeCode(item), if (item.grandparentTitle != null) item.title ?? '']
      : ['${item.year ?? ''}', duracaoDe(item.durationMs) ?? ''];
  final linha = partes.where((parte) => parte.isNotEmpty).join(' · ');
  return linha.isEmpty ? null : linha;
}

/// O que está tocando, embaixo à esquerda no player da TV: o logo da obra (ou o nome, sem logo) e uma linha.
///
/// Ao vivo, o selo "Ao vivo" abre a linha enquanto a imagem está na ponta da transmissão.
class IdentidadeDoPlayerTv extends StatelessWidget {
  const IdentidadeDoPlayerTv({super.key, required this.item, this.aoVivo = false, this.naPonta = false});

  final MediaItem item;
  final bool aoVivo;
  final bool naPonta;

  /// Caixa do logo na referência de 1600 do player (360 × 110 na de 1920).
  static const Size caixaDoLogo = Size(300, 92);

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.sobreVideo(context);
    final obra = item.grandparentTitle ?? item.displayTitle;
    final linha = aoVivo ? null : linhaDoPlayerTv(item);
    final nome = Text(
      obra,
      style: Tipo.titulo(tema).copyWith(fontSize: HeisucaBase.tamanhoDestaque),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (aoVivo)
          nome
        else
          HeisucaTitleLogo(
            item: item,
            client: cgflixClientFor(context, item),
            width: caixaDoLogo.width,
            height: caixaDoLogo.height,
            fallbackWidth: double.infinity,
            alignment: Alignment.bottomLeft,
            fallbackBuilder: (_) => Align(alignment: Alignment.bottomLeft, child: nome),
          ),
        if (linha != null || (aoVivo && naPonta)) const SizedBox(height: Forma.espaco2),
        if (linha != null)
          Text(
            linha,
            style: Tipo.texto(tema).copyWith(fontSize: HeisucaBase.tamanhoTvTexto),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        if (aoVivo && naPonta) const _SeloAoVivo(),
      ],
    );
  }
}

class _SeloAoVivo extends StatelessWidget {
  const _SeloAoVivo();

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.sobreVideo(context);
    return DecoratedBox(
      decoration: ShapeDecoration(color: tema.selo, shape: Forma.pilula()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Forma.espaco3, vertical: Forma.espaco1),
        child: Text(t.liveTv.live, style: Tipo.subtitulo(tema).copyWith(color: tema.sobre(tema.selo))),
      ),
    );
  }
}
