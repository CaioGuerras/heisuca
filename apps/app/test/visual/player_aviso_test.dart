// Avisos do player no celular, sobre uma cena de mentira.
//   HEISUCA_SNAPSHOT=1 flutter test test/visual/player_aviso_test.dart --update-goldens
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/utils/dialogs.dart';

import 'heisuca_snapshot.dart';

void main() {
  const telas = {'deitada': (Size(914, 412), 1.0), 'mini130': (Size(640, 320), 1.3), 'em_pe': (Size(412, 914), 1.0)};
  final avisos = <String, void Function(BuildContext)>{
    'lento': (c) => showUnplayableMediaDialog(
      c,
      formatReason: 'HEVC 10-bit em 4K',
      cause: UnplayableMediaCause.slowDeliveryOrDevice,
      alternativeResolution: '720p',
    ),
    'formato': (c) => showUnplayableMediaDialog(c, formatReason: 'HEVC 10-bit em 4K', alternativeResolution: '1080p'),
    'telas': showPlaybackNotAllowedDialog,
  };

  for (final MapEntry(key: tela, value: (tamanho, letra)) in telas.entries) {
    for (final MapEntry(key: aviso, value: mostrar) in avisos.entries) {
      testWidgets('$aviso $tela', (tester) async {
        unawaited(LocaleSettings.setLocale(AppLocale.pt));
        await heisucaLoadFonts();
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = tamanho;
        addTearDown(tester.view.reset);
        late BuildContext anfitriao;
        await tester.pumpWidget(
          TranslationProvider(
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              builder: (context, filho) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(letra)),
                child: filho!,
              ),
              home: Builder(
                builder: (context) {
                  anfitriao = context;
                  return const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF2E4A57), Color(0xFFC78B5A), Color(0xFF3A2430)],
                      ),
                    ),
                    child: SizedBox.expand(),
                  );
                },
              ),
            ),
          ),
        );
        mostrar(anfitriao);
        await tester.pumpAndSettle();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/player_aviso_${aviso}_$tela.png'));
      }, skip: !heisucaSnapshotEnabled);
    }
  }
}
