import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/connection/connection.dart';
import 'package:heisuca/connection/connection_registry.dart';
import 'package:heisuca/connection/plex_account_setup.dart';
import 'package:heisuca/exceptions/media_server_exceptions.dart';
import 'package:heisuca/heisuca/heisuca_add_plex_screen.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/profiles/plex_home_service.dart';
import 'package:heisuca/profiles/profile_connection_registry.dart';
import 'package:heisuca/services/plex_auth_service.dart';
import 'package:heisuca/services/storage_service.dart';
import 'package:heisuca/utils/media_server_http_client.dart';
import 'package:heisuca/utils/platform_detector.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import '../test_helpers/prefs.dart';
import '../test_helpers/profile_stack.dart';
import '../test_helpers/pump.dart';

/// Login já autorizado no navegador: o PIN é aceito na primeira consulta.
class _PlexQueAutoriza extends PlexAuthService {
  _PlexQueAutoriza(this.aoCriarPin)
    : super.forTesting(http: MediaServerHttpClient(client: MockClient((_) async => http.Response('{}', 200))));

  final VoidCallback aoCriarPin;

  @override
  Future<Map<String, dynamic>> createPin() async {
    aoCriarPin();
    return {'id': 1, 'code': 'ABCD'};
  }

  @override
  Future<String?> pollPinUntilClaimed(
    int pinId, {
    Duration timeout = const Duration(minutes: 2),
    bool Function()? shouldCancel,
    Duration initialBackoff = const Duration(seconds: 1),
    Duration maxBackoff = const Duration(seconds: 5),
  }) async => 'token-da-conta';
}

final _semRede = MediaServerHttpException(
  type: MediaServerHttpErrorType.connectionError,
  message: "Failed host lookup: 'plex.tv'",
);

/// Relato de 24/12: na volta do navegador a rede ainda não achava `plex.tv`, a
/// tela mostrou a exceção crua e o login autorizado se perdeu.
void main() {
  late ProfileStack pilha;
  late int logins;
  late List<String> tokens;
  late List<Object?> respostas;

  setUpAll(() => LocaleSettings.setLocaleSync(AppLocale.en));

  setUp(() {
    resetSharedPreferencesForTest();
    TvDetectionService.debugReset();
    TvDetectionService.setForceTVSync(false);
    logins = 0;
    tokens = [];
    respostas = [];
  });

  tearDown(() {
    TvDetectionService.debugReset();
    TvDetectionService.setForceTVSync(false);
  });

  /// Cada chamada consome uma resposta: um erro a lançar ou `null`, a conta que
  /// respondeu. A conta vem sem servidor para a prova parar na própria tela.
  Future<PlexAccountRegistration> cadastrar({
    required String token,
    required ConnectionRegistry connections,
    required ProfileConnectionRegistry profileConnections,
    required StorageService storage,
    required PlexHomeService plexHome,
  }) async {
    tokens.add(token);
    final resposta = respostas.length > 1 ? respostas.removeAt(0) : respostas.single;
    if (resposta != null) throw resposta;
    return (
      connection: PlexAccountConnection(
        id: 'plex.conta',
        accountToken: token,
        clientIdentifier: 'aparelho',
        accountLabel: 'conta',
        servers: const [],
        createdAt: DateTime(2026, 12, 24),
      ),
      homeUsersFetched: true,
      existedBefore: false,
      username: 'conta',
      email: '',
    );
  }

  Future<void> entrar(WidgetTester tester) async {
    pilha = (await tester.runAsync(ProfileStack.create))!;
    addTearDown(() => tester.runAsync(pilha.dispose));
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ConnectionRegistry>.value(value: pilha.connections),
          Provider<ProfileConnectionRegistry>.value(value: pilha.profileConnections),
          Provider<PlexHomeService>.value(value: pilha.plexHome),
        ],
        child: TranslationProvider(
          child: MaterialApp(
            theme: cgflixAppTheme(CgflixThemeVariant.isis),
            home: HeisucaAddPlexScreen(
              criarServico: () async => _PlexQueAutoriza(() => logins++),
              cadastrar: cadastrar,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Exibir Código QR'));
    await pumpUntil(tester, () => tokens.isNotEmpty);
  }

  testWidgets('a rede que volta logo depois do navegador não derruba o login', (tester) async {
    respostas = [_semRede, _semRede, null];
    await entrar(tester);

    await tester.pump(const Duration(seconds: 10));
    await pumpUntil(tester, () => find.textContaining('Nenhum servidor Plex').evaluate().isNotEmpty);

    expect(tokens, ['token-da-conta', 'token-da-conta', 'token-da-conta']);
    expect(logins, 1);
  });

  testWidgets('sem rede, a tela explica em texto claro e tenta de novo com o mesmo login', (tester) async {
    respostas = [_semRede];
    await entrar(tester);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 10));
    }

    final tentar = find.text('Tentar de novo');
    await pumpUntil(tester, () => tentar.evaluate().isNotEmpty);
    expect(find.textContaining('Exception'), findsNothing);
    expect(find.textContaining('host lookup'), findsNothing);
    expect(find.textContaining('plex.tv'), findsNothing);
    expect(find.textContaining('Seu login foi aceito'), findsOneWidget);

    final antes = tokens.length;
    respostas = [null];
    await tester.ensureVisible(tentar);
    await tester.tap(tentar);
    await pumpUntil(tester, () => find.textContaining('Nenhum servidor Plex').evaluate().isNotEmpty);

    expect(tokens.length, antes + 1);
    expect(tokens.toSet(), {'token-da-conta'});
    expect(logins, 1, reason: 'tentar de novo não pode pedir outro login no navegador');
    expect(tentar, findsNothing);
  });

  testWidgets('login recusado pelo Plex não insiste e pede para entrar outra vez', (tester) async {
    respostas = [MediaServerHttpException(type: MediaServerHttpErrorType.unknown, statusCode: 401)];
    await entrar(tester);
    await pumpUntil(tester, () => find.textContaining('recusou este login').evaluate().isNotEmpty);

    expect(tokens, hasLength(1));
    expect(find.text('Exibir Código QR'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsNothing);
    expect(find.textContaining('Exception'), findsNothing);
  });

  testWidgets('a TV segue como estava: uma tentativa só, sem o botão novo', (tester) async {
    await TvDetectionService.getInstance(forceTv: true);
    TvDetectionService.setForceTVSync(true);
    respostas = [_semRede];
    await entrar(tester);
    await tester.pump(const Duration(seconds: 10));
    await pumpUntil(tester, () => find.textContaining('Falha ao conectar com o Plex').evaluate().isNotEmpty);

    expect(tokens, hasLength(1));
    expect(find.text('Tentar de novo'), findsNothing);
  });
}
