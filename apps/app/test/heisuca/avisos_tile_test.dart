import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/heisuca/avisos/avisos_service.dart';
import 'package:heisuca/heisuca/avisos/avisos_tile.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/widgets/focusable_list_tile.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const channel = MethodChannel('teste/avisos-tile');
  late AvisosService service;
  late bool permission;
  late bool enabled;
  late int permissionRequests;
  setUp(() async {
    await LocaleSettings.setLocale(AppLocale.pt);
  });
  Future<void> prepare() async {
    permission = true;
    enabled = false;
    permissionRequests = 0;
    service = AvisosService(
      channel: channel,
      url: 'https://avisos.example/',
      hosts: 'midia.example',
      isAndroid: () => true,
      isTV: () => false,
      client: MockClient((_) async => http.Response('{"ok":true,"ultimo":0}', 200)),
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'estado':
          return {
            'ligado': enabled,
            'aparelho': 'instalacao_teste',
            'owner': jsonEncode(['p', 's', 'u', 'https://midia.example/']),
          };
        case 'pedirPermissao':
          permissionRequests++;
          return permission;
        case 'ligar':
          enabled = true;
          return true;
        case 'desligar':
          enabled = false;
          return true;
      }
      return null;
    });
    service.bind(
      const AvisosSession(
        profileId: 'p',
        serverId: 's',
        userId: 'u',
        baseUrl: 'https://midia.example/',
        token: 'token-falso',
      ),
    );
    await service.refresh();
  }

  tearDown(() async {
    service.dispose();
    await LocaleSettings.setLocale(AppLocale.en);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  Widget app({double scale = 1}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: Scaffold(
        body: SingleChildScrollView(child: AvisosTile(service: service)),
      ),
    ),
  );

  testWidgets('chave usa texto pt-BR, pede permissão só ao ligar e reflete desligamento', (tester) async {
    await prepare();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(permissionRequests, 0);
    expect(find.text('Avisos no aparelho'), findsOneWidget);
    expect(find.textContaining('Nada de aviso de madrugada (23h às 8h).'), findsOneWidget);
    expect(service.visible, isTrue);
    expect(service.busy, isFalse);
    await tester.tap(find.byType(FocusableSwitchListTile));
    await tester.pumpAndSettle();
    expect(permissionRequests, 1, reason: 'busy=${service.busy}, enabled=${service.enabled}');
    expect(enabled, isTrue);
    expect(tester.widget<FocusableSwitchListTile>(find.byType(FocusableSwitchListTile)).value, isTrue);
    await tester.tap(find.byType(FocusableSwitchListTile));
    await tester.pumpAndSettle();
    expect(enabled, isFalse);
    expect(permissionRequests, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('negação conserva chave desligada e orienta liberar no sistema, inclusive com letra grande', (
    tester,
  ) async {
    await prepare();
    permission = false;
    await tester.pumpWidget(app(scale: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Avisos no aparelho'));
    await tester.pumpAndSettle();
    expect(enabled, isFalse);
    expect(find.text(t.settings.deviceNoticesPermission), findsOneWidget);
    expect(tester.widget<FocusableSwitchListTile>(find.byType(FocusableSwitchListTile)).value, isFalse);
    expect(tester.takeException(), isNull);
  });
}
