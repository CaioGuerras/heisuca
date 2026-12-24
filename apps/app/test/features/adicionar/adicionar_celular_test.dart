import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/design/componentes/botao.dart';
import 'package:heisuca/features/adicionar/tela_adicionar.dart';
import 'package:heisuca/media/media_browser_dialect.dart';
import 'package:heisuca/profiles/profile.dart';
import 'package:heisuca/screens/settings/add_connection_screen.dart';
import 'package:heisuca/screens/settings/add_jellyfin_screen.dart';
import 'package:heisuca/screens/settings/add_plex_account_screen.dart';
import 'package:heisuca/services/jellyfin_auth_service.dart';
import 'package:heisuca/services/jellyfin_lan_discovery_service.dart';
import 'package:heisuca/theme/mono_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../test_helpers/prefs.dart';

/// Servidor de mentira. [produto] nulo: nenhum endereço responde.
JellyfinConnectionAuthService _servico(String? produto, {bool quickConnect = false, List<Uri>? pedidos}) {
  http.Response json(Object? corpo) =>
      http.Response(jsonEncode(corpo), 200, headers: {'content-type': 'application/json'});
  return JellyfinConnectionAuthService(
    clientName: 'Heisuca',
    clientVersion: 'teste',
    deviceName: 'Celular',
    produto: 'Jellyfin ou Emby',
    testHttpClientFactory: () => MockClient((pedido) async {
      pedidos?.add(pedido.url);
      if (produto == null) throw http.ClientException('sem resposta', pedido.url);
      return switch (pedido.url.path) {
        '/System/Info/Public' => json({
          'Id': 'srv',
          'ServerName': 'Sala',
          'Version': '10.11.2',
          'ProductName': produto,
        }),
        '/QuickConnect/Enabled' => json(quickConnect),
        '/QuickConnect/Initiate' => json({'Code': '482913', 'Secret': 's'}),
        '/QuickConnect/Connect' => json({'Authenticated': false}),
        _ => http.Response('', 404),
      };
    }),
  );
}

DiscoveredJellyfinServer _naRede(String nome, String endereco, {String id = 'srv'}) =>
    DiscoveredJellyfinServer(address: endereco, id: id, name: nome, dialect: MediaBrowserDialect.jellyfin);

void main() {
  setUp(resetSharedPreferencesForTest);

  Future<void> abrir(
    WidgetTester tester, {
    String? produto = 'Jellyfin Server',
    bool quickConnect = false,
    List<DiscoveredJellyfinServer> achados = const [],
    List<Uri>? pedidos,
    VoidCallback? aoUsarOutroPerfil,
  }) async {
    tester.view.physicalSize = const Size(412, 914);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: monoTheme(dark: true),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<bool>(
                builder: (_) => AddJellyfinScreen.celular(
                  aoUsarPlex: () {},
                  aoUsarOutroPerfil: aoUsarOutroPerfil,
                  authServiceFactory: () => _servico(produto, quickConnect: quickConnect, pedidos: pedidos),
                  localDiscoveryFactory: () => achados,
                ),
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  Future<void> procurar(WidgetTester tester, String endereco) async {
    await tester.enterText(find.byType(TextField), endereco);
    await tester.pump();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
  }

  testWidgets('"Continuar" só aparece quando há endereço', (tester) async {
    await abrir(tester);
    expect(find.text('Onde estão seus filmes?'), findsOneWidget);
    expect(find.byType(Botao), findsNothing);

    await tester.enterText(find.byType(TextField), 'casa.example.com');
    await tester.pump();
    expect(find.widgetWithText(Botao, 'Continuar'), findsOneWidget);
  });

  testWidgets('descobre que é Jellyfin e oferece o Quick Connect', (tester) async {
    await abrir(tester, quickConnect: true);
    await procurar(tester, 'casa.example.com');
    expect(find.text('Entre na sua conta'), findsOneWidget);
    expect(find.text('Sala'), findsOneWidget);
    expect(find.text('Jellyfin 10.11.2'), findsOneWidget);
    expect(find.text('Usar Quick Connect'), findsOneWidget);
  });

  testWidgets('descobre que é Emby, sem perguntar, e não oferece Quick Connect', (tester) async {
    await abrir(tester, produto: 'Emby Server', quickConnect: true);
    await procurar(tester, 'casa.example.com');
    expect(find.text('Emby 10.11.2'), findsOneWidget);
    expect(find.text('Usar Quick Connect'), findsNothing);
  });

  testWidgets('endereço sem porta tenta as portas dos dois produtos, só com proteção', (tester) async {
    final pedidos = <Uri>[];
    await abrir(tester, produto: null, pedidos: pedidos);
    await procurar(tester, 'casa.example.com');
    expect(pedidos.map((u) => u.scheme).toSet(), {'https'});
    expect(pedidos.map((u) => u.port).toSet(), {443, 8096, 8920});
  });

  testWidgets('sem resposta, diz o que houve e deixa o endereço no campo', (tester) async {
    await abrir(tester, produto: null);
    await procurar(tester, 'casa.example.com');
    expect(find.text('Onde estão seus filmes?'), findsOneWidget);
    expect(find.text('casa.example.com'), findsOneWidget);
    expect(find.textContaining('Jellyfin ou Emby.'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Jellyfin ou Emby')), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'outra.example.com');
    await tester.pump();
    expect(find.text('Pode ser Jellyfin ou Emby. O Heisuca descobre sozinho.'), findsOneWidget);
  });

  testWidgets('servidor achado na rede conecta com um toque', (tester) async {
    await abrir(tester, achados: [_naRede('Sala', 'https://sala.example.com')]);
    expect(find.text('Encontrado na sua rede'), findsOneWidget);
    await tester.tap(find.text('Conectar'));
    await tester.pumpAndSettle();
    expect(find.text('Entre na sua conta'), findsOneWidget);
  });

  testWidgets('servidor da rede que só anuncia http:// é tentado com proteção', (tester) async {
    final pedidos = <Uri>[];
    await abrir(tester, achados: [_naRede('Sala', 'http://192.168.0.10:8096')], pedidos: pedidos);
    await tester.tap(find.text('Conectar'));
    await tester.pumpAndSettle();
    expect(pedidos.map((u) => u.scheme).toSet(), {'https'});
    expect(find.text('Entre na sua conta'), findsOneWidget);
  });

  testWidgets('e, se não aceitar, o erro diz por quê', (tester) async {
    await abrir(tester, produto: null, achados: [_naRede('Sala', 'http://192.168.0.10:8096')]);
    await tester.tap(find.text('Conectar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('não respondeu com proteção'), findsOneWidget);
  });

  testWidgets('o caminho anunciado pelo servidor vai junto', (tester) async {
    final pedidos = <Uri>[];
    await abrir(tester, achados: [_naRede('Sala', 'http://casa.example.com:8096/jellyfin/')], pedidos: pedidos);
    await tester.tap(find.text('Conectar'));
    await tester.pumpAndSettle();
    expect(pedidos, isNotEmpty);
    expect(pedidos.every((u) => u.isScheme('https') && u.path.startsWith('/jellyfin/')), isTrue, reason: '$pedidos');
  });

  testWidgets('o voltar desfaz uma etapa por vez', (tester) async {
    await abrir(tester, quickConnect: true);
    await procurar(tester, 'casa.example.com');
    await tester.tap(find.text('Usar Quick Connect'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('482913'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Entre na sua conta'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Onde estão seus filmes?'), findsOneWidget);
    expect(find.text('casa.example.com'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Voltar'));
    await tester.pumpAndSettle();
    expect(find.text('abrir'), findsOneWidget);
  });

  testWidgets('"Trocar" volta ao endereço', (tester) async {
    await abrir(tester);
    await procurar(tester, 'casa.example.com');
    await tester.tap(find.text('Trocar'));
    await tester.pumpAndSettle();
    expect(find.text('Onde estão seus filmes?'), findsOneWidget);
  });

  testWidgets('"Usar a conexão de outro perfil" só aparece para um perfil escolhido', (tester) async {
    await abrir(tester);
    expect(find.byType(EtapaDoEndereco), findsOneWidget);
    expect(tester.widget<EtapaDoEndereco>(find.byType(EtapaDoEndereco)).outros, hasLength(1));
    await tester.pumpWidget(const SizedBox.shrink());

    await abrir(tester, aoUsarOutroPerfil: () {});
    expect(tester.widget<EtapaDoEndereco>(find.byType(EtapaDoEndereco)).outros, hasLength(2));
  });

  group('AddConnectionScreen no celular', () {
    Future<void> abrirEscolha(WidgetTester tester, {Profile? perfil}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: monoTheme(dark: true),
          home: AddConnectionScreen(targetProfile: perfil),
        ),
      );
      await tester.pump();
    }

    testWidgets('abre direto na pergunta e leva ao Plex', (tester) async {
      await abrirEscolha(tester);
      expect(find.text('Onde estão seus filmes?'), findsOneWidget);
      await tester.tap(find.text('Entrar com a conta Plex'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(AddPlexAccountScreen), findsOneWidget);
    });

    testWidgets('leva o perfil escolhido', (tester) async {
      final perfil = Profile.local(id: 'p', displayName: 'Sala', sortOrder: 0, createdAt: DateTime(2026));
      await abrirEscolha(tester, perfil: perfil);
      expect(tester.widget<AddJellyfinScreen>(find.byType(AddJellyfinScreen)).targetProfile, same(perfil));
    });
  });
}
