import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/cgflix/cgflix_navigation.dart';
import 'package:heisuca/features/baixados/ligacao.dart';
import 'package:heisuca/features/baixados/tela_baixados.dart';
import 'package:heisuca/screens/downloads/downloads_screen.dart';
import 'package:heisuca/utils/platform_detector.dart';

import '../../design/componentes/apoio.dart';

void main() {
  tearDown(TvDetectionService.debugReset);

  // Sem conexão, o menu do topo do celular abre os baixados por cima da tela principal.
  testWidgets('o menu abre os baixados da V2 no celular e os de antes na TV e no computador', (tester) async {
    late Widget celular;
    late Widget tv;
    late Widget computador;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          debugDefaultTargetPlatformOverride = TargetPlatform.android;
          TvDetectionService.debugSetTvOverride(false);
          celular = CgflixPages.downloads(context);
          TvDetectionService.debugSetTvOverride(true);
          tv = CgflixPages.downloads(context);
          TvDetectionService.debugSetTvOverride(false);
          debugDefaultTargetPlatformOverride = TargetPlatform.linux;
          computador = CgflixPages.downloads(context);
          debugDefaultTargetPlatformOverride = null;
          return const SizedBox.shrink();
        },
      ),
    );
    expect(celular, isA<PaginaDosBaixados>());
    expect(tv, isA<DownloadsScreen>());
    expect(computador, isA<DownloadsScreen>());
  });

  testWidgets('como página tem Voltar; como aba, não', (tester) async {
    var voltou = 0;
    Widget tela(VoidCallback? aoVoltar) =>
        naTela(TelaBaixados(grupos: const [], totalBytes: 0, aoExplorar: () {}, aoVoltar: aoVoltar));
    await tester.pumpWidget(tela(null));
    expect(find.bySemanticsLabel('Voltar'), findsNothing);
    await tester.pumpWidget(tela(() => voltou++));
    await tester.tap(find.bySemanticsLabel('Voltar'));
    await tester.pumpAndSettle();
    expect(voltou, 1);
    expect(find.text('Baixados'), findsOneWidget);
  });
}
