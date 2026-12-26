import '../../exceptions/media_server_exceptions.dart';
import '../../providers/multi_server_provider.dart';
import '../../services/jellyfin_client.dart';

/// Quantos números tem o código da Conexão Rápida.
const int casasDoCodigo = 6;

/// Só os números de [texto]: colar "123 456" ou "123-456" vale o mesmo que digitar.
String soNumeros(String texto) => texto.replaceAll(RegExp(r'[^0-9]'), '');

/// O servidor respondeu que a Conexão Rápida está desligada.
class ConexaoRapidaDesligada implements Exception {
  const ConexaoRapidaDesligada();
}

/// O servidor não reconhece mais a sessão deste celular.
class SessaoVencida implements Exception {
  const SessaoVencida();
}

/// Uma conta deste celular que pode autorizar outro aparelho a entrar com ela.
class AlvoDaAutorizacao {
  const AlvoDaAutorizacao({
    required this.chave,
    required this.servidor,
    required this.usuario,
    required this.ligada,
    required this.autorizar,
  });

  factory AlvoDaAutorizacao.doJellyfin(JellyfinClient cliente) => AlvoDaAutorizacao(
    chave: cliente.connection.id,
    servidor: cliente.connection.serverName,
    usuario: cliente.connection.userName,
    ligada: cliente.cgflixQuickConnectLigado,
    autorizar: (codigo) => _autorizar(cliente, codigo),
  );

  final String chave;
  final String servidor;
  final String usuario;

  /// O servidor aceita a Conexão Rápida agora?
  final Future<bool> Function() ligada;

  /// Aprova o código. Falha com [ConexaoRapidaDesligada], [SessaoVencida] ou o erro do servidor.
  final Future<void> Function(String codigo) autorizar;

  /// O Jellyfin responde 401 tanto para sessão vencida quanto para a função desligada: pergunta de novo para saber.
  static Future<void> _autorizar(JellyfinClient cliente, String codigo) async {
    try {
      await cliente.cgflixAuthorizeQuickConnect(codigo);
    } on MediaServerHttpException catch (erro) {
      if (erro.statusCode != 401) rethrow;
      var ligada = true;
      try {
        ligada = await cliente.cgflixQuickConnectLigado();
      } catch (_) {
        // Sem resposta: vale o que o 401 diz por si, que a sessão não serve mais.
      }
      throw ligada ? const SessaoVencida() : const ConexaoRapidaDesligada();
    }
  }
}

/// As contas conectadas que podem autorizar: só Jellyfin. Emby não tem a função e o Plex usa plex.tv/link.
List<AlvoDaAutorizacao> alvosDaAutorizacao(MultiServerProvider? servidores) => [
  for (final cliente in servidores?.serverManager.visibleOnlineClients.values ?? const Iterable<Never>.empty())
    if (cliente is JellyfinClient && cliente.connection.dialect.supportsQuickConnect)
      AlvoDaAutorizacao.doJellyfin(cliente),
];

/// O que dizer quando a autorização falha, e se vale mandar o mesmo código outra vez.
class FalhaDaAutorizacao {
  const FalhaDaAutorizacao(this.mensagem, {this.mesmoCodigo = false});

  factory FalhaDaAutorizacao.de(Object erro) {
    if (erro is ConexaoRapidaDesligada) return desligada;
    if (erro is SessaoVencida) return _sessao;
    if (erro is! MediaServerHttpException) return _semMotivo;
    return switch (erro.statusCode) {
      null => switch (erro.type) {
        MediaServerHttpErrorType.connectionTimeout ||
        MediaServerHttpErrorType.receiveTimeout ||
        MediaServerHttpErrorType.connectionError => _semRede,
        _ => _semMotivo,
      },
      400 || 404 => _codigo,
      401 => _sessao,
      403 => _semPermissao,
      502 || 503 || 504 => _servidorFora,
      >= 500 => _recusado,
      _ => _semMotivo,
    };
  }

  final String mensagem;

  /// O código ainda pode estar certo: a falha foi no caminho.
  final bool mesmoCodigo;

  static const desligada = FalhaDaAutorizacao(
    'A Conexão Rápida está desligada neste servidor. Quem cuida dele pode ligar.',
  );
  static const _sessao = FalhaDaAutorizacao('Sua sessão venceu. Entre de novo para autorizar.');
  static const _codigo = FalhaDaAutorizacao(
    'Esse código não existe ou já venceu. Confira os números no aparelho e digite de novo.',
  );
  static const _semPermissao = FalhaDaAutorizacao('A sua conta não pode autorizar aparelhos neste servidor.');
  static const _recusado = FalhaDaAutorizacao('O servidor não aceitou esse código. Peça um código novo no aparelho.');
  static const _servidorFora = FalhaDaAutorizacao(
    'O servidor não respondeu agora. Tente de novo em instantes.',
    mesmoCodigo: true,
  );
  static const _semRede = FalhaDaAutorizacao(
    'Sem conexão com o servidor. Confira a internet e tente de novo.',
    mesmoCodigo: true,
  );
  static const _semMotivo = FalhaDaAutorizacao('Não deu para autorizar agora. Tente de novo.', mesmoCodigo: true);
}
