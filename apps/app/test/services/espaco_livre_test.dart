import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/services/espaco_livre.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const canal = MethodChannel('app.heisuca/device');
  final mensageiro = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => mensageiro.setMockMethodCallHandler(canal, null));

  test('pergunta ao Android pela pasta e devolve os bytes', () async {
    MethodCall? chamada;
    mensageiro.setMockMethodCallHandler(canal, (c) async {
      chamada = c;
      return 5 << 30;
    });
    expect(await espacoLivreEm('/dados/baixados'), 5 << 30);
    expect(chamada!.method, 'getFreeSpaceBytes');
    expect(chamada!.arguments, '/dados/baixados');
  });

  test('aparelho cheio é zero, não "não sei"', () async {
    mensageiro.setMockMethodCallHandler(canal, (_) async => 0);
    expect(await espacoLivreEm('/dados'), 0);
    mensageiro.setMockMethodCallHandler(canal, (_) async => -1);
    expect(await espacoLivreEm('/dados'), isNull);
  });

  test('sem resposta do sistema, não inventa número', () async {
    expect(await espacoLivreEm('/dados'), isNull);
    mensageiro.setMockMethodCallHandler(canal, (_) async => null);
    expect(await espacoLivreEm('/dados'), isNull);
    mensageiro.setMockMethodCallHandler(canal, (_) async => throw PlatformException(code: 'erro'));
    expect(await espacoLivreEm('/dados'), isNull);
  });
}
