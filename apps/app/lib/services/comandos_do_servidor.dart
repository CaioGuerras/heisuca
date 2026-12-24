import 'dart:math' as math;

import 'package:flutter/widgets.dart' show StringCharacters;

import '../media/ids.dart';
import '../utils/base_notifier.dart';

/// O que o painel do Jellyfin pode pedir a este aparelho pelo canal da sessão.
sealed class ComandoDoServidor {
  const ComandoDoServidor(this.serverId);

  final ServerId serverId;
}

/// Mensagem escrita por quem administra o servidor.
class MensagemDoServidor extends ComandoDoServidor {
  const MensagemDoServidor(super.serverId, {required this.titulo, required this.texto, required this.duracao});

  /// Nulo quando a pessoa não escreveu título.
  final String? titulo;
  final String texto;
  final Duration duracao;
}

/// Parar o que veio deste servidor.
class PararReproducao extends ComandoDoServidor {
  const PararReproducao(super.serverId);
}

/// Leva os comandos do canal até a tela.
class ComandosDoServidorNotifier extends BaseNotifier<ComandoDoServidor> {
  static final ComandosDoServidorNotifier _instance = ComandosDoServidorNotifier._internal();

  factory ComandosDoServidorNotifier() => _instance;

  ComandosDoServidorNotifier._internal();

  void chegou(ComandoDoServidor comando) => notify(comando);
}

/// Título que o Jellyfin põe sozinho quando ninguém escreveu um.
const _tituloAutomatico = 'Message from Server';

const _tempoPadrao = Duration(seconds: 8);
const _tempoMaximo = Duration(seconds: 30);

/// Lê um quadro do canal. Formatos conferidos na fonte do Jellyfin 10.11:
///
/// ```json
/// {"MessageType": "GeneralCommand", "Data": {"Name": "DisplayMessage",
///   "Arguments": {"Header": "…", "Text": "…", "TimeoutMs": "5000"}}}
/// {"MessageType": "Playstate", "Data": {"Command": "Stop"}}
/// ```
///
/// Devolve nulo para todo o resto, inclusive os comandos que o app não atende.
ComandoDoServidor? lerComandoDoServidor(ServerId serverId, Map<String, dynamic> quadro) {
  final dados = quadro['Data'];
  if (dados is! Map) return null;
  switch (quadro['MessageType']) {
    case 'GeneralCommand' when dados['Name'] == 'DisplayMessage':
      final argumentos = dados['Arguments'];
      return argumentos is Map ? _lerMensagem(serverId, argumentos) : null;
    case 'Playstate' when dados['Command'] == 'Stop':
      return PararReproducao(serverId);
    default:
      return null;
  }
}

MensagemDoServidor? _lerMensagem(ServerId serverId, Map<dynamic, dynamic> argumentos) {
  final texto = _limpar(argumentos['Text'], maximo: 500);
  if (texto.isEmpty) return null;
  final titulo = _limpar(argumentos['Header'], maximo: 80).replaceAll('\n', ' ');
  return MensagemDoServidor(
    serverId,
    titulo: titulo.isEmpty || titulo == _tituloAutomatico ? null : titulo,
    texto: texto,
    duracao: _tempoNaTela(argumentos['TimeoutMs'], texto),
  );
}

/// O tempo pedido, desde que dê para ler o texto e não prenda a tela.
Duration _tempoNaTela(Object? pedido, String texto) {
  // O Jellyfin manda o número como texto.
  final pedidoMs = pedido is num ? pedido.toInt() : int.tryParse('$pedido');
  final leituraMs = 4000 + 60 * texto.length;
  final ms = math.max(pedidoMs ?? _tempoPadrao.inMilliseconds, leituraMs);
  return Duration(milliseconds: math.min(ms, _tempoMaximo.inMilliseconds));
}

/// Caracteres de controle e os que invertem a direção do texto. O que une
/// emojis compostos (U+200D) fica.
final _invisiveis = RegExp(
  '[\u0000-\u0009\u000B-\u001F\u007F-\u009F\u200B\u200E\u200F\u202A-\u202E\u2060-\u2069\uFEFF]',
);

String _limpar(Object? bruto, {required int maximo}) {
  if (bruto is! String) return '';
  final limpo = bruto
      .replaceAll('\r\n', '\n')
      .replaceAll('\t', ' ')
      .replaceAll(_invisiveis, '')
      .replaceAll(RegExp(' {2,}'), ' ')
      .replaceAll(RegExp(' ?\n ?'), '\n')
      .replaceAll(RegExp('\n{3,}'), '\n\n')
      .trim();
  final letras = limpo.characters;
  return letras.length <= maximo ? limpo : '${letras.take(maximo - 1).string.trimRight()}…';
}
