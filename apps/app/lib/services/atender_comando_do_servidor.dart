import '../i18n/strings.g.dart';
import '../utils/app_logger.dart';
import '../utils/global_key_utils.dart';
import '../utils/snackbar_helper.dart';
import 'comandos_do_servidor.dart';
import 'playback_coordinator.dart';

/// Faz o que o servidor pediu. [videoAberto] é a chave do que está no player
/// (`servidor:item`), ou nulo sem vídeo.
///
/// Um servidor só para o que é dele: o pedido de um não fecha o filme de outro.
Future<void> atenderComandoDoServidor(ComandoDoServidor comando, {required String? videoAberto}) async {
  final reproducao = PlaybackCoordinator.instance;
  switch (comando) {
    case MensagemDoServidor():
      showServerMessageSnackBar(
        titulo: comando.titulo ?? t.messages.serverMessage,
        texto: comando.texto,
        duracao: comando.duracao,
        sobreOVideo: reproducao.hasVideoSession,
      );
    case PararReproducao(:final serverId):
      if (!reproducao.hasVideoSession) return reproducao.pararMusicaDe(serverId);
      if (videoAberto == null || parseGlobalKey(videoAberto)?.serverId != serverId) return;
      if (!await reproducao.stopVideoAndExit()) {
        appLogger.w('Pedido de parar do servidor: o player não pôde fechar agora');
      }
  }
}
