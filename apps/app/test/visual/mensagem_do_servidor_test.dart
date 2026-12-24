// Mensagem de quem administra o servidor, sobre uma cena de mentira.
//   HEISUCA_SNAPSHOT=1 flutter test test/visual/mensagem_do_servidor_test.dart --update-goldens
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/main.dart' show rootShell;
import 'package:heisuca/utils/snackbar_helper.dart';

import 'heisuca_snapshot.dart';

void main() {
  setUp(() => LocaleSettings.setLocale(AppLocale.pt));

  const curta = 'O servidor reinicia às 22h.';
  final longa = 'Hoje à noite vamos trocar um disco do servidor e tudo fica fora do ar por uma hora. ' * 6;
  final casos = <String, (Size, double, CgflixThemeVariant, String)>{
    'em_pe': (const Size(412, 914), 1.0, CgflixThemeVariant.isis, curta),
    'claro': (const Size(412, 914), 1.0, CgflixThemeVariant.heitor, longa),
    'deitada': (const Size(914, 412), 1.0, CgflixThemeVariant.isis, curta),
    'mini130': (const Size(640, 320), 1.3, CgflixThemeVariant.isis, longa),
  };

  for (final MapEntry(key: nome, value: (tamanho, letra, variante, texto)) in casos.entries) {
    testWidgets(nome, (tester) async {
      await heisucaLoadFonts();
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = tamanho;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: cgflixAppTheme(variante),
            builder: (context, filho) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(letra)),
              child: rootShell(filho),
            ),
            home: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF2E4A57), Color(0xFFC78B5A), Color(0xFF3A2430)],
                ),
              ),
              child: SizedBox.expand(),
            ),
          ),
        ),
      );
      showServerMessageSnackBar(
        titulo: t.messages.serverMessage,
        texto: texto,
        duracao: const Duration(seconds: 8),
        sobreOVideo: true,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/mensagem_$nome.png'));
    }, skip: !heisucaSnapshotEnabled);
  }
}
