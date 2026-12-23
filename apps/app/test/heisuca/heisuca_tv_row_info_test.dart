import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/heisuca/tv/heisuca_tv_inicio_fileiras.dart';
import 'package:heisuca/media/media_item.dart';
import 'package:heisuca/media/media_backend.dart';
import 'package:heisuca/media/media_kind.dart';
import 'package:heisuca/utils/platform_detector.dart';

void main() {
  setUp(() => TvDetectionService.debugSetTvOverride(true));
  tearDown(() => TvDetectionService.debugSetTvOverride(null));
  const longo = 'Um título muito longo que precisa terminar com reticências';
  final items = [
    MediaItem(
      id: 'a',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.movie,
      title: longo,
      year: 2026,
      durationMs: 5400000,
    ),
    MediaItem(id: 'b', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'Segundo filme', year: 2025),
    MediaItem(id: 'c', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'Terceiro filme'),
  ];
  final cartoes = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_CartaoDoInicio');

  Future<List<String>> mount(WidgetTester tester) async {
    final focados = <String>[];
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              HeisucaTvMediaRow(
                title: 'Filmes',
                items: items,
                onItemTap: (_) {},
                aoFocarItem: (item) => focados.add(item.id),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    return focados;
  }

  /// O nome embaixo da arte tem uma linha; o que ocupa o lugar da arte que falta tem até três.
  Finder legenda(String nome) => find.byWidgetPredicate((w) => w is Text && w.data == nome && w.maxLines == 1);

  Future<void> focus(WidgetTester tester, int index) async {
    tester.state<HeisucaTvMediaRowState>(find.byType(HeisucaTvMediaRow)).focar(index);
    await tester.pumpAndSettle();
  }

  testWidgets('o foco avisa a tela e só redesenha os dois cartões da troca', (tester) async {
    final focados = await mount(tester);
    await focus(tester, 0);
    final altura = tester.getSize(find.byType(HeisucaTvMediaRow)).height;
    final terceiro = tester.element(cartoes.at(2));
    final rebuilt = <String>[];
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      if (builtOnce && (identical(element, terceiro) || element.widget is HeisucaTvMediaRow)) {
        rebuilt.add(element.widget.runtimeType.toString());
      }
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    await focus(tester, 1);
    debugOnRebuildDirtyWidget = null;
    expect(focados, ['a', 'b']);
    expect(rebuilt, isEmpty);
    expect(tester.getSize(find.byType(HeisucaTvMediaRow)).height, altura, reason: 'a fileira não muda de altura');
    expect(tester.takeException(), isNull);
  });

  testWidgets('o nome aparece só no cartão em foco, em uma linha com reticências', (tester) async {
    await mount(tester);
    expect(legenda(longo), findsNothing);
    await focus(tester, 0);
    final text = tester.widget<Text>(legenda(longo));
    expect(text.overflow, TextOverflow.ellipsis);
    expect(text.style!.fontSize, 24, reason: 'medida do app da Samsung');
    await focus(tester, 1);
    expect(legenda(longo), findsNothing);
    expect(legenda('Segundo filme'), findsOneWidget);
  });
}
