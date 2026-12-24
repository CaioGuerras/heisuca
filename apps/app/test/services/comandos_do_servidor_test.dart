import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/main.dart' show rootShell;
import 'package:heisuca/media/ids.dart';
import 'package:heisuca/services/atender_comando_do_servidor.dart';
import 'package:heisuca/services/comandos_do_servidor.dart';
import 'package:heisuca/services/playback_coordinator.dart';
import 'package:heisuca/services/jellyfin_client.dart';
import 'package:heisuca/services/library_events/media_browser_library_event_socket.dart';
import 'package:heisuca/utils/platform_detector.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../test_helpers/backend_client_fixtures.dart';

void main() {
  final servidor = ServerId('casa');

  Map<String, dynamic> mensagem(Map<String, Object?> argumentos) => {
    'MessageType': 'GeneralCommand',
    'Data': {'Name': 'DisplayMessage', 'Arguments': argumentos},
  };

  MensagemDoServidor lida(Map<String, Object?> argumentos) =>
      lerComandoDoServidor(servidor, mensagem(argumentos))! as MensagemDoServidor;

  group('ler o comando', () {
    test('mensagem com título, texto e tempo em texto, como o Jellyfin manda', () {
      final m = lida({'Header': 'Aviso', 'Text': 'Oi', 'TimeoutMs': '15000'});
      expect((m.titulo, m.texto, m.duracao), ('Aviso', 'Oi', const Duration(seconds: 15)));
    });

    test('título automático do servidor, em inglês, conta como sem título', () {
      expect(lida({'Header': 'Message from Server', 'Text': 'Oi'}).titulo, isNull);
      expect(lida({'Header': '  ', 'Text': 'Oi'}).titulo, isNull);
      expect(lida({'Text': 'Oi'}).titulo, isNull);
    });

    test('o tempo dá para ler o texto e nunca prende a tela', () {
      expect(lida({'Text': 'Oi'}).duracao, const Duration(seconds: 8));
      expect(lida({'Text': 'Oi', 'TimeoutMs': '1'}).duracao, greaterThanOrEqualTo(const Duration(seconds: 4)));
      expect(lida({'Text': 'a' * 200, 'TimeoutMs': '1000'}).duracao, const Duration(seconds: 16));
      expect(lida({'Text': 'Oi', 'TimeoutMs': '99999999'}).duracao, const Duration(seconds: 30));
      expect(lida({'Text': 'Oi', 'TimeoutMs': 12000}).duracao, const Duration(seconds: 12));
      expect(lida({'Text': 'Oi', 'TimeoutMs': 'x'}).duracao, const Duration(seconds: 8));
    });

    test('limpa controle e inversão de texto, corta o que é longo demais', () {
      final m = lida({'Header': 'T' * 300, 'Text': ' a\u0000b\u202Ec \r\n\n\n\nd  '});
      expect(m.texto, 'abc\n\nd');
      expect(m.titulo!.length, lessThanOrEqualTo(80));
      expect(lida({'Text': 'é' * 2000}).texto.length, lessThanOrEqualTo(500));
    });

    test('mensagem vazia ou quadro torto não vira nada', () {
      for (final quadro in <Map<String, dynamic>>[
        mensagem({'Header': 'Aviso', 'Text': '   '}),
        mensagem({}),
        {'MessageType': 'GeneralCommand', 'Data': 'x'},
        {
          'MessageType': 'GeneralCommand',
          'Data': {'Name': 'DisplayMessage'},
        },
        {
          'MessageType': 'GeneralCommand',
          'Data': {'Name': 'GoHome', 'Arguments': <String, String>{}},
        },
        {'MessageType': 'Playstate'},
        {
          'MessageType': 'Playstate',
          'Data': {'Command': 'Pause'},
        },
        {
          'MessageType': 'Play',
          'Data': {
            'ItemIds': ['1'],
          },
        },
        {'MessageType': 'LibraryChanged', 'Data': <String, Object>{}},
      ]) {
        expect(lerComandoDoServidor(servidor, quadro), isNull, reason: '$quadro');
      }
    });

    test('parar', () {
      final c = lerComandoDoServidor(servidor, {
        'MessageType': 'Playstate',
        'Data': {'Command': 'Stop', 'ControllingUserId': 'x'},
      });
      expect(c, isA<PararReproducao>());
      expect(c!.serverId, servidor);
    });
  });

  group('parar', () {
    late int saidas;
    late int musicas;
    Future<void> desligar() async {}
    Future<void> pararMusica() async => musicas++;

    setUp(() {
      saidas = 0;
      musicas = 0;
      addTearDown(() {
        PlaybackCoordinator.instance.unregisterVideoSession(desligar);
        PlaybackCoordinator.instance.unregisterMusicSession(pararMusica);
      });
    });

    void video() => PlaybackCoordinator.instance.registerVideoSession(
      shutdown: desligar,
      stopAndExit: () async {
        saidas++;
        return true;
      },
    );
    void musica(String? de) =>
        PlaybackCoordinator.instance.registerMusicSession(stopAndDispose: pararMusica, servidor: () => de);

    test('fecha o vídeo do mesmo servidor', () async {
      video();
      await atenderComandoDoServidor(PararReproducao(servidor), videoAberto: 'casa:42');
      expect(saidas, 1);
    });

    test('não toca no vídeo de outro servidor', () async {
      video();
      await atenderComandoDoServidor(PararReproducao(servidor), videoAberto: 'amigo:42');
      await atenderComandoDoServidor(PararReproducao(servidor), videoAberto: null);
      expect(saidas, 0);
    });

    test('música: só a do mesmo servidor', () async {
      musica('amigo');
      await atenderComandoDoServidor(PararReproducao(servidor), videoAberto: null);
      musica(null);
      await atenderComandoDoServidor(PararReproducao(servidor), videoAberto: null);
      expect(musicas, 0);
      musica('casa');
      await atenderComandoDoServidor(PararReproducao(servidor), videoAberto: null);
      expect(musicas, 1);
    });

    test('nada tocando: nada acontece', () async {
      await atenderComandoDoServidor(PararReproducao(servidor), videoAberto: null);
    });
  });

  group('na tela', () {
    setUp(() => LocaleSettings.setLocale(AppLocale.pt));
    tearDown(() => LocaleSettings.setLocale(AppLocale.en));

    Future<void> abrir(WidgetTester tester) =>
        tester.pumpWidget(MaterialApp(builder: (_, filho) => rootShell(filho), home: const Text('Início')));

    testWidgets('mostra título e texto, e o toque fecha', (tester) async {
      await abrir(tester);
      await atenderComandoDoServidor(
        MensagemDoServidor(servidor, titulo: null, texto: 'Reinicia às 22h.', duracao: const Duration(seconds: 8)),
        videoAberto: null,
      );
      await tester.pumpAndSettle();
      expect(find.text('Mensagem do servidor'), findsOneWidget);
      expect(find.text('Reinicia às 22h.'), findsOneWidget);
      await tester.tap(find.text('Reinicia às 22h.'));
      await tester.pumpAndSettle();
      expect(find.text('Reinicia às 22h.'), findsNothing);
    });

    testWidgets('a mensagem nova troca a anterior e some sozinha', (tester) async {
      await abrir(tester);
      for (final texto in ['Primeira', 'Segunda']) {
        await atenderComandoDoServidor(
          MensagemDoServidor(servidor, titulo: 'Aviso', texto: texto, duracao: const Duration(seconds: 8)),
          videoAberto: null,
        );
        await tester.pumpAndSettle();
      }
      expect(find.text('Primeira'), findsNothing);
      expect(find.text('Segunda'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpAndSettle();
      expect(find.text('Segunda'), findsNothing);
    });
  });

  group('quem declara o controle ao servidor', () {
    late List<http.Request> pedidos;

    setUp(() => pedidos = []);
    tearDown(() {
      TvDetectionService.debugSetTvOverride(null);
      TvDetectionService.debugSetAutomotiveOverride(null);
    });

    MediaBrowserLibraryEventSocket canal({bool emby = false}) {
      final http.Client rede = MockClient((pedido) async {
        pedidos.add(pedido);
        return http.Response('', 204);
      });
      final JellyfinClient cliente = emby ? testEmbyClient(httpClient: rede) : testJellyfinClient(httpClient: rede);
      addTearDown(cliente.close);
      final canal = cliente.createLibraryEventChannel()! as MediaBrowserLibraryEventSocket;
      addTearDown(canal.dispose);
      return canal;
    }

    test('celular com Jellyfin: mensagem e parar', () async {
      TvDetectionService.debugSetTvOverride(false);
      final c = canal();
      expect(c.aoReceberComando, isNotNull);
      await c.declararControle!();
      expect(pedidos.single.url.path, '/Sessions/Capabilities/Full');
      expect(jsonDecode(pedidos.single.body), {
        'PlayableMediaTypes': <String>[],
        'SupportedCommands': ['DisplayMessage'],
        'SupportsMediaControl': true,
        'SupportsSync': false,
      });
    });

    void igualAHoje(String nome, void Function() preparar, {bool emby = false, TargetPlatform? plataforma}) {
      test('$nome fica igual a hoje', () {
        debugDefaultTargetPlatformOverride = plataforma;
        try {
          preparar();
          final c = canal(emby: emby);
          expect(c.declararControle, isNull);
          expect(c.aoReceberComando, isNull);
          expect(c.registerCapabilities, emby ? isNotNull : isNull);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }

    igualAHoje('Android TV', () => TvDetectionService.debugSetTvOverride(true));
    igualAHoje('carro', () {
      TvDetectionService.debugSetTvOverride(false);
      TvDetectionService.debugSetAutomotiveOverride(true);
    });
    igualAHoje('computador', () {}, plataforma: TargetPlatform.windows);
    igualAHoje('Emby no celular', () => TvDetectionService.debugSetTvOverride(false), emby: true);
  });
}
