import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:heisuca/heisuca/avisos/avisos_service.dart';
import 'package:heisuca/heisuca/avisos/avisos_link_handler.dart';
import '../test_helpers/backend_client_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('teste/avisos');
  const session = AvisosSession(
    profileId: 'perfil',
    serverId: 'server',
    userId: 'usuario',
    baseUrl: 'https://midia.example/',
    token: 'token-falso',
  );
  late List<MethodCall> calls;
  late List<http.Request> requests;
  late Map<String, dynamic> state;
  late bool permission;
  late int status;
  late String responseBody;
  late bool nativeFailure;
  late AvisosService service;
  setUp(() {
    calls = [];
    requests = [];
    state = {'ligado': false, 'aparelho': 'instalacao_teste'};
    permission = true;
    status = 200;
    responseBody = '{"ok":true,"ultimo":42}';
    nativeFailure = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'estado':
          return Map<String, dynamic>.of(state);
        case 'pedirPermissao':
          return permission;
        case 'ligar':
          if (nativeFailure) throw PlatformException(code: 'armazenamento');
          state.addAll({'ligado': true, 'owner': call.arguments['owner']});
          return true;
        case 'desligar':
          state['ligado'] = false;
          return true;
      }
      throw MissingPluginException();
    });
    service = AvisosService(
      channel: channel,
      url: 'https://avisos.example/base/',
      hosts: 'midia.example',
      isAndroid: () => true,
      isTV: () => false,
      client: MockClient((request) async {
        requests.add(request);
        return http.Response(responseBody, status);
      }),
    );
  });
  tearDown(() {
    service.dispose();
  });
  bool visible({
    bool android = true,
    bool tv = false,
    String url = 'https://avisos.example/',
    String hosts = 'midia.example',
    String server = 'https://midia.example/',
  }) => AvisosService.available(android: android, tv: tv, url: url, hosts: hosts, serverUrl: server);
  Future<void> bind() async {
    service.bind(session);
    await service.refresh();
  }

  test('chave restrita a Android celular, URL https e host exato permitido', () {
    expect(visible(), isTrue);
    expect(visible(tv: true), isFalse);
    expect(visible(android: false), isFalse);
    expect(visible(url: ''), isFalse);
    expect(visible(url: 'http://avisos.example/'), isFalse);
    expect(visible(url: 'https://usuario@avisos.example/'), isFalse);
    expect(visible(url: 'https://avisos.example/?destino=outro'), isFalse);
    expect(visible(url: 'https://avisos.example/#fragmento'), isFalse);
    expect(visible(hosts: ''), isFalse);
    expect(visible(server: 'https://outro.example/'), isFalse);
    expect(visible(server: 'https://midia.example.intruso/'), isFalse);
    expect(visible(server: 'http://midia.example/'), isFalse);
    expect(visible(hosts: 'outro.example, MIDIA.EXAMPLE '), isTrue);
  });
  test('liga após permissão e POST; desliga pelo nativo com o token antigo', () async {
    await bind();
    await service.setEnabled(true);
    expect(service.enabled, isTrue);
    expect(requests.single.url.toString(), 'https://avisos.example/base/app');
    expect(requests.single.headers['X-Emby-Token'], 'token-falso');
    expect(requests.single.followRedirects, isFalse);
    expect(jsonDecode(requests.single.body), {'ligado': true, 'aparelho': 'instalacao_teste'});
    final native = calls.firstWhere((call) => call.method == 'ligar');
    expect(native.arguments['cursor'], 42);
    expect(native.arguments['token'], 'token-falso');
    expect(calls.indexWhere((c) => c.method == 'pedirPermissao'), lessThan(calls.indexOf(native)));
    await service.setEnabled(false);
    expect(service.enabled, isFalse);
    expect(state['ligado'], isFalse);
  });
  test('permissão negada mantém desligado sem enviar token', () async {
    await bind();
    permission = false;
    await expectLater(
      service.setEnabled(true),
      throwsA(isA<AvisosFailure>().having((e) => e.permissionDenied, 'permissão', true)),
    );
    expect(service.enabled, isFalse);
    expect(requests, isEmpty);
    expect(calls.where((c) => c.method == 'ligar'), isEmpty);
  });
  for (final failureStatus in [401, 500]) {
    test('HTTP $failureStatus mantém desligado', () async {
      await bind();
      status = failureStatus;
      await expectLater(service.setEnabled(true), throwsA(isA<AvisosFailure>()));
      expect(service.enabled, isFalse);
      expect(calls.where((c) => c.method == 'ligar'), isEmpty);
    });
  }
  test('host não permitido nunca recebe token', () async {
    service.bind(
      const AvisosSession(profileId: 'p', serverId: 's', userId: 'u', baseUrl: 'https://fora.example/', token: 'outro'),
    );
    await service.refresh();
    await expectLater(service.setEnabled(true), throwsA(isA<AvisosFailure>()));
    expect(requests, isEmpty);
  });

  test('conexão Emby, mesmo no host autorizado, não habilita a função', () async {
    final client = testEmbyClient(connection: testEmbyConnection(baseUrl: session.baseUrl));
    service.bindClient(session.profileId, session.serverId, client);
    await service.refresh();
    expect(service.visible, isFalse);
    await expectLater(service.setEnabled(true), throwsA(isA<AvisosFailure>()));
    expect(requests, isEmpty);
    client.close();
  });
  test('trocar a fonte desliga registro antigo e não liga automaticamente', () async {
    await bind();
    await service.setEnabled(true);
    service.bind(
      const AvisosSession(
        profileId: 'perfil',
        serverId: 'outro',
        userId: 'usuario',
        baseUrl: 'https://outro.example/',
        token: 'outro',
      ),
    );
    await service.refresh();
    expect(service.enabled, isFalse);
    expect(state['ligado'], isFalse);
    expect(calls.where((c) => c.method == 'desligar'), hasLength(1));
  });
  test('sair invalida a sessão e desliga o nativo', () async {
    await bind();
    await service.setEnabled(true);
    await service.endSession();
    expect(service.visible, isFalse);
    expect(state['ligado'], isFalse);
  });
  test('reabre com registro da mesma conta; 404 nativo atualiza chave', () async {
    state.addAll({'ligado': true, 'owner': session.owner});
    await bind();
    expect(service.enabled, isTrue);
    expect(calls.where((c) => c.method == 'desligar'), isEmpty);
    state['ligado'] = false;
    await service.refresh();
    expect(service.enabled, isFalse);
  });
  test('link abre item apenas para a conta e fonte ativas', () async {
    await bind();
    final link = Uri(
      scheme: 'heisuca',
      host: 'aviso',
      queryParameters: {'owner': session.owner, 'item': '123'},
    ).toString();
    expect(service.itemFromLink(link), '123');
    await service.endSession();
    expect(service.itemFromLink(link), isNull);
  });
  test('troca de conta durante HTTP desfaz registro aceito sem ligar nativo', () async {
    final response = Completer<http.Response>();
    var count = 0;
    final raced = AvisosService(
      channel: channel,
      url: 'https://avisos.example/',
      hosts: 'midia.example',
      isAndroid: () => true,
      isTV: () => false,
      client: MockClient((request) async {
        count++;
        return count == 1 ? response.future : http.Response('{"ok":true}', 200);
      }),
    );
    raced.bind(session);
    await raced.refresh();
    final enabling = raced.setEnabled(true);
    while (count == 0) {
      await Future<void>.delayed(Duration.zero);
    }
    final ending = raced.endSession();
    await Future<void>.delayed(Duration.zero);
    expect(calls.where((c) => c.method == 'desligar'), hasLength(1), reason: 'cancela antes de o POST terminar');
    response.complete(http.Response('{"ok":true,"ultimo":7}', 200));
    await enabling;
    await ending;
    expect(count, 2);
    expect(calls.where((c) => c.method == 'ligar'), isEmpty);
    expect(raced.enabled, isFalse);
    raced.dispose();
  });

  test('início sem conta desliga um registro persistido de outra sessão', () async {
    state.addAll({'ligado': true, 'owner': session.owner});
    service.bindClient(null, null, null);
    await service.refresh();
    expect(state['ligado'], isFalse);
    expect(calls.where((c) => c.method == 'desligar'), hasLength(1));
  });

  test('credencial substituída encerra o registro com o token anterior', () async {
    await bind();
    await service.setEnabled(true);
    service.bind(
      AvisosSession(
        profileId: session.profileId,
        serverId: session.serverId,
        userId: session.userId,
        baseUrl: session.baseUrl,
        token: 'token-novo',
      ),
    );
    await service.refresh();
    expect(service.enabled, isFalse);
    expect(state['ligado'], isFalse);
  });

  test('falha nativa desfaz o POST aceito sem marcar a chave como ligada', () async {
    await bind();
    nativeFailure = true;
    await expectLater(service.setEnabled(true), throwsA(isA<AvisosFailure>()));
    expect(service.enabled, isFalse);
    expect(requests.map((r) => jsonDecode(r.body)['ligado']), [true, false]);
  });

  for (final invalid in ['{"ok":true}', '{"ok":true,"ultimo":-1}', '{"ok":false}', 'resposta inválida']) {
    test('resposta inválida ($invalid) mantém desligado e desfaz possível registro', () async {
      await bind();
      responseBody = invalid;
      await expectLater(service.setEnabled(true), throwsA(isA<AvisosFailure>()));
      expect(service.enabled, isFalse);
      expect(calls.where((c) => c.method == 'ligar'), isEmpty);
      expect(requests.map((r) => jsonDecode(r.body)['ligado']), [true, false]);
    });
  }

  test('id de instalação inválido impede o POST', () async {
    await bind();
    state['aparelho'] = '../outro';
    await expectLater(service.setEnabled(true), throwsA(isA<AvisosFailure>()));
    expect(requests, isEmpty);
  });

  String link({String? owner, String item = '123'}) => Uri(
    scheme: 'heisuca',
    host: 'aviso',
    queryParameters: {'owner': owner ?? session.owner, 'item': item},
  ).toString();

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('toque frio aguarda a conexão e abre a ficha uma única vez; toque quente abre outra', () async {
    final readiness = ChangeNotifier();
    var ready = false;
    final opened = <String>[];
    final handler = AvisosLinkHandler<String>(
      service: service,
      readiness: readiness,
      ready: () => ready,
      load: (id) async => id,
      open: opened.add,
    );
    handler.handle(link());
    await settle();
    expect(opened, isEmpty);
    await bind();
    ready = true;
    readiness.notifyListeners();
    await settle();
    expect(opened, ['123']);
    readiness.notifyListeners();
    handler.handle(link(item: '456'));
    await settle();
    expect(opened, ['123', '456']);
    handler.dispose();
    readiness.dispose();
  });

  test('link de outra conta ou sem item não busca nem abre ficha', () async {
    await bind();
    final readiness = ChangeNotifier();
    var searches = 0;
    var opened = 0;
    final handler = AvisosLinkHandler<String>(
      service: service,
      readiness: readiness,
      ready: () => true,
      load: (id) async {
        searches++;
        return id;
      },
      open: (_) => opened++,
    );
    handler.handle(link(owner: 'outra-conta'));
    handler.handle(link(item: ''));
    await settle();
    expect(searches, 0);
    expect(opened, 0);
    handler.dispose();
    readiness.dispose();
  });

  test('resposta da ficha após sair e voltar à mesma conta não abre', () async {
    await bind();
    final readiness = ChangeNotifier();
    final response = Completer<String>();
    var opened = false;
    final handler = AvisosLinkHandler<String>(
      service: service,
      readiness: readiness,
      ready: () => true,
      load: (_) => response.future,
      open: (_) => opened = true,
    );
    handler.handle(link());
    await service.endSession();
    await bind();
    response.complete('123');
    await settle();
    expect(opened, isFalse);
    handler.dispose();
    readiness.dispose();
  });

  test('toque mais recente prevalece sobre busca anterior e desmontar cancela a abertura', () async {
    await bind();
    final readiness = ChangeNotifier();
    final first = Completer<String>();
    final last = Completer<String>();
    final opened = <String>[];
    final handler = AvisosLinkHandler<String>(
      service: service,
      readiness: readiness,
      ready: () => true,
      load: (id) => id == '123' ? first.future : last.future,
      open: opened.add,
    );
    handler.handle(link());
    handler.handle(link(item: '456'));
    first.complete('123');
    await settle();
    expect(opened, isEmpty);
    handler.dispose();
    last.complete('456');
    await settle();
    expect(opened, isEmpty);
    readiness.dispose();
  });
}
