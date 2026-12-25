import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/database/app_database.dart';
import 'package:heisuca/exceptions/media_server_exceptions.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/media/ids.dart';
import 'package:heisuca/media/media_backend.dart';
import 'package:heisuca/media/media_kind.dart';
import 'package:heisuca/services/plex_api_cache.dart';
import 'package:heisuca/services/plex_client.dart';
import 'package:heisuca/utils/error_message_utils.dart';
import 'package:heisuca/utils/platform_detector.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../test_helpers/backend_client_fixtures.dart';
import '../test_helpers/media_items.dart';

/// No celular, quem baixa é a pilha HTTP do Android, que só aceita https
/// (`network_security_config.xml`). O Plex da rede de casa costuma responder em
/// `http://ip:32400`: a navegação funciona, o download era recusado.
void main() {
  const local = 'http://192.168.0.10:32400';
  const seguro = 'https://192-168-0-10.abc.plex.direct:32400';
  const remoto = 'https://203-0-113-7.abc.plex.direct:32400';

  late AppDatabase db;
  late List<Uri> sondas;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    PlexApiCache.initialize(db);
    sondas = [];
    TvDetectionService.debugSetTvOverride(false);
  });

  tearDown(() async {
    TvDetectionService.debugSetTvOverride(null);
    await db.close();
  });

  http.Response json(Object corpo) =>
      http.Response(jsonEncode(corpo), 200, headers: {'content-type': 'application/json'});

  /// [quemResponde]: endereço → identidade que ele diz ter.
  PlexClient cliente({
    String base = local,
    List<String> enderecos = const [local, seguro, remoto],
    Map<String, String> quemResponde = const {},
  }) {
    final client = testPlexClient(
      baseUrl: base,
      serverId: ServerId('server-id'),
      prioritizedEndpoints: enderecos,
      handler: (_) async => json({
        'MediaContainer': {
          'Metadata': [
            {
              'ratingKey': '42',
              'type': 'movie',
              'Media': [
                {
                  'id': 7,
                  'Part': [
                    {'id': 10, 'key': '/library/parts/10/file.mkv'},
                  ],
                },
              ],
            },
          ],
        },
      }),
      endpointProbeHttpClientFactory: () => MockClient((pedido) async {
        sondas.add(pedido.url);
        final identidade = quemResponde[pedido.url.origin];
        if (identidade == null) throw http.ClientException('sem resposta', pedido.url);
        return json({
          'MediaContainer': {'machineIdentifier': identidade},
        });
      }),
    );
    addTearDown(client.close);
    return client;
  }

  final filme = testMediaItem(id: '42', backend: MediaBackend.plex, kind: MediaKind.movie, serverId: 'server-id');

  Future<Uri> baixarDe(PlexClient client) async => Uri.parse((await client.resolveDownload(filme)).videoUrl!);

  test('servidor em http na rede de casa: baixa pelo endereço https do mesmo servidor', () async {
    final client = cliente(quemResponde: {seguro: 'server-id', remoto: 'server-id'});

    final url = await baixarDe(client);

    expect(url.origin, seguro);
    expect(url.path, '/library/parts/10/file.mkv');
    expect(url.queryParameters['X-Plex-Token'], 'token');
    expect(client.config.baseUrl, local, reason: 'a navegação continua no endereço de antes');
  });

  test('o https da rede de casa não responde: usa o próximo', () async {
    final url = await baixarDe(cliente(quemResponde: {remoto: 'server-id'}));

    expect(url.origin, remoto);
  });

  test('endereço que é de outro servidor não recebe o token', () async {
    final url = await baixarDe(cliente(quemResponde: {seguro: 'outro-servidor', remoto: 'server-id'}));

    expect(url.origin, remoto);
    expect(sondas.map((s) => s.path).toSet(), {'/identity'});
    expect(sondas.any((s) => s.toString().contains('token')), isFalse);
  });

  test('nenhum https responde: diz o motivo certo, sem culpar o aparelho', () async {
    final erro = await cliente().resolveDownload(filme).then<Object?>((_) => null, onError: (Object e) => e);

    expect(erro, isA<MediaServerUrlException>());
    expect(localizedErrorReason(erro!), t.downloads.reasonNoSecureAddress);
  });

  group('servidor atrás de um caminho', () {
    test('o https com caminho próprio entra inteiro no endereço', () async {
      const comCaminho = 'https://casa.example.com/plex';
      final url = await baixarDe(
        cliente(enderecos: const [local, comCaminho], quemResponde: {'https://casa.example.com': 'server-id'}),
      );

      expect(url.origin, 'https://casa.example.com');
      expect(url.path, '/plex/library/parts/10/file.mkv');
      expect(url.queryParameters['X-Plex-Token'], 'token');
    });

    test('o caminho do http não vai junto para o https', () async {
      const comCaminho = 'http://192.168.0.10/plex';
      final url = await baixarDe(
        cliente(base: comCaminho, enderecos: const [comCaminho, seguro], quemResponde: {seguro: 'server-id'}),
      );

      expect(url.origin, seguro);
      expect(url.path, '/library/parts/10/file.mkv');
    });
  });

  test('servidor que já está em https fica como estava, sem sondar nada', () async {
    final url = await baixarDe(cliente(base: remoto));

    expect(url.origin, remoto);
    expect(sondas, isEmpty);
  });

  test('na TV nada muda', () async {
    TvDetectionService.debugSetTvOverride(true);

    final url = await baixarDe(cliente(quemResponde: {seguro: 'server-id'}));

    expect(url.origin, local);
    expect(sondas, isEmpty);
  });

  test('fora do Android nada muda', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final url = await baixarDe(cliente(quemResponde: {seguro: 'server-id'}));

      expect(url.origin, local);
      expect(sondas, isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
