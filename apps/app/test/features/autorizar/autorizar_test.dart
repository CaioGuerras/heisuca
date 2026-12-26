import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/exceptions/media_server_exceptions.dart';
import 'package:heisuca/features/autorizar/autorizar.dart';
import 'package:heisuca/media/media_browser_dialect.dart';
import 'package:heisuca/services/jellyfin_client.dart';
import 'package:heisuca/utils/log_redaction_manager.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../test_helpers/backend_client_fixtures.dart';

MediaServerHttpException _http(int codigo) =>
    MediaServerHttpException(type: MediaServerHttpErrorType.unknown, statusCode: codigo, message: 'HTTP $codigo');

MediaServerHttpException _rede(MediaServerHttpErrorType tipo) => MediaServerHttpException(type: tipo, message: 'x');

/// Um Jellyfin de mentira: responde [autorizacao] ao código e [ligada] à pergunta "está ligada?".
(AlvoDaAutorizacao, List<http.Request>) _servidor({
  int autorizacao = 200,
  Object? ligada = true,
  int statusLigada = 200,
  String? pagina,
}) {
  final pedidos = <http.Request>[];
  final cliente = JellyfinClient.forTesting(
    connection: testJellyfinConnection(serverName: 'Sala', userName: 'Ana', userId: 'ana-1'),
    httpClient: MockClient((pedido) async {
      pedidos.add(pedido);
      const json = {'content-type': 'application/json'};
      if (pagina != null) return http.Response(pagina, 200, headers: {'content-type': 'text/html'});
      return switch (pedido.url.path) {
        '/QuickConnect/Authorize' => http.Response('true', autorizacao, headers: json),
        '/QuickConnect/Enabled' => http.Response(jsonEncode(ligada), statusLigada, headers: json),
        _ => http.Response('', 404),
      };
    }),
  );
  return (AlvoDaAutorizacao.doJellyfin(cliente), pedidos);
}

void main() {
  test('o código colado com espaço, traço ou texto vira só números', () {
    expect(soNumeros('123 456'), '123456');
    expect(soNumeros(' 123-456\n'), '123456');
    expect(soNumeros('Código: 482913'), '482913');
    expect(soNumeros('abc'), '');
  });

  group('no servidor', () {
    test('manda o código e o usuário deste celular', () async {
      final (alvo, pedidos) = _servidor();
      expect((alvo.servidor, alvo.usuario), ('Sala', 'Ana'));
      await alvo.autorizar('482913');
      expect(pedidos.single.method, 'POST');
      expect(pedidos.single.url.path, '/QuickConnect/Authorize');
      expect(pedidos.single.url.queryParameters, {'code': '482913', 'userId': 'ana-1'});
    });

    test('o código não aparece no log', () async {
      addTearDown(LogRedactionManager.clearTrackedValues);
      await _servidor(autorizacao: 500).$1.autorizar('482913').catchError((_) {});
      expect(LogRedactionManager.redact('POST /QuickConnect/Authorize?code=482913'), isNot(contains('482913')));
    });

    test('o endereço vem sem o protocolo', () {
      expect(_servidor().$1.endereco, isNot(contains('://')));
      expect(_servidor().$1.endereco, isNotEmpty);
    });

    test('sabe se a Conexão Rápida está ligada', () async {
      expect(await _servidor().$1.ligada(), isTrue);
      expect(await _servidor(ligada: false).$1.ligada(), isFalse);
      await expectLater(_servidor(statusLigada: 503).$1.ligada(), throwsA(isA<MediaServerHttpException>()));
    });

    test('uma página no lugar da resposta (Wi-Fi com login) não vale como desligada nem como pronto', () async {
      final (alvo, _) = _servidor(pagina: '<html>Entre no Wi-Fi</html>');
      await expectLater(alvo.ligada(), throwsA(anything));
      await expectLater(alvo.autorizar('482913'), throwsA(anything));
      final falha = FalhaDaAutorizacao.de(await alvo.autorizar('482913').then<Object>((_) => '', onError: (e) => e));
      expect(falha.mesmoCodigo, isTrue);
    });

    test('401 com a função desligada não culpa a sessão', () async {
      await expectLater(
        _servidor(autorizacao: 401, ligada: false).$1.autorizar('482913'),
        throwsA(isA<ConexaoRapidaDesligada>()),
      );
      await expectLater(_servidor(autorizacao: 401).$1.autorizar('482913'), throwsA(isA<SessaoVencida>()));
      await expectLater(
        _servidor(autorizacao: 401, statusLigada: 500).$1.autorizar('482913'),
        throwsA(isA<SessaoVencida>()),
      );
    });

    test('os outros erros passam como vieram', () async {
      await expectLater(
        _servidor(autorizacao: 404).$1.autorizar('482913'),
        throwsA(isA<MediaServerHttpException>().having((e) => e.statusCode, 'status', 404)),
      );
    });
  });

  test('o Emby não tem Conexão Rápida', () {
    expect(MediaBrowserDialect.jellyfin.supportsQuickConnect, isTrue);
    expect(MediaBrowserDialect.emby.supportsQuickConnect, isFalse);
    expect(alvosDaAutorizacao(null), isEmpty);
  });

  test('cada falha diz o que fazer, e só a do caminho guarda o código', () {
    final casos = <Object, (String, bool)>{
      _http(400): ('não existe ou já venceu', false),
      _http(404): ('não existe ou já venceu', false),
      _http(401): ('Sua sessão venceu', false),
      _http(403): ('não pode autorizar', false),
      _http(500): ('Peça um código novo', false),
      _http(502): ('não respondeu agora', true),
      _http(503): ('não respondeu agora', true),
      _http(504): ('não respondeu agora', true),
      _http(418): ('Não deu para autorizar', true),
      _rede(MediaServerHttpErrorType.connectionError): ('Confira a internet', true),
      _rede(MediaServerHttpErrorType.connectionTimeout): ('Confira a internet', true),
      _rede(MediaServerHttpErrorType.receiveTimeout): ('Confira a internet', true),
      _rede(MediaServerHttpErrorType.unknown): ('Não deu para autorizar', true),
      const ConexaoRapidaDesligada(): ('está desligada neste servidor', false),
      const SessaoVencida(): ('Sua sessão venceu', false),
      StateError('x'): ('Não deu para autorizar', true),
    };
    for (final MapEntry(key: erro, value: (trecho, mesmoCodigo)) in casos.entries) {
      final falha = FalhaDaAutorizacao.de(erro);
      expect(falha.mensagem, contains(trecho), reason: '$erro');
      expect(falha.mesmoCodigo, mesmoCodigo, reason: '$erro');
      expect(falha.mensagem, isNot(contains('!')));
    }
  });
}
