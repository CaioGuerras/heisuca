import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:heisuca/services/jellyfin_client.dart';

import '../test_helpers/backend_client_fixtures.dart';

void main() {
  test('manda o texto puro para a rota oficial de registros do Jellyfin', () async {
    final pedidos = <http.Request>[];
    final cliente = testJellyfinClient(
      httpClient: MockClient((pedido) async {
        pedidos.add(pedido);
        return http.Response(
          jsonEncode({'FileName': 'upload_Heisuca_2.0.56.log'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    expect(await cliente.enviarDiagnostico('TV de teste\nação concluída'), EnvioDoDiagnostico.enviado);
    expect(pedidos, hasLength(1));
    expect(pedidos.single.method, 'POST');
    expect(pedidos.single.url.path, '/ClientLog/Document');
    expect(pedidos.single.headers['content-type'], startsWith('text/plain'));
    expect(utf8.decode(pedidos.single.bodyBytes), 'TV de teste\nação concluída');
  });

  // 403: o dono do servidor desligou o recebimento. 404: servidor sem essa rota.
  for (final codigo in [403, 404]) {
    test('$codigo quer dizer que o servidor não recebe', () async {
      final cliente = testJellyfinClient(httpClient: MockClient((_) async => http.Response('', codigo)));
      expect(await cliente.enviarDiagnostico('texto'), EnvioDoDiagnostico.naoRecebe);
    });
  }

  for (final codigo in [413, 500, 503]) {
    test('$codigo é falha: dá para tentar de novo', () async {
      final cliente = testJellyfinClient(httpClient: MockClient((_) async => http.Response('', codigo)));
      expect(await cliente.enviarDiagnostico('texto'), EnvioDoDiagnostico.falhou);
    });
  }

  test('sem rede não estoura erro', () async {
    final cliente = testJellyfinClient(httpClient: MockClient((_) async => throw http.ClientException('sem rede')));
    expect(await cliente.enviarDiagnostico('texto'), EnvioDoDiagnostico.falhou);
  });

  test('o Emby não tem essa rota: nem tenta', () async {
    var pedidos = 0;
    final cliente = testEmbyClient(
      httpClient: MockClient((_) async {
        pedidos++;
        return http.Response('', 200);
      }),
    );
    expect(cliente.recebeDiagnostico, isFalse);
    expect(await cliente.enviarDiagnostico('texto'), EnvioDoDiagnostico.naoRecebe);
    expect(pedidos, 0);
    expect(testJellyfinClient().recebeDiagnostico, isTrue);
  });
}
