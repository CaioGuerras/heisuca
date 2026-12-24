// Baixados no celular, com dados de exemplo.
//   HEISUCA_SNAPSHOT=1 flutter test test/visual/baixados_test.dart --update-goldens
// HEISUCA_ARTE=/pasta usa as imagens .jpg dessa pasta no lugar das cenas pintadas.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/design/tema.dart';
import 'package:heisuca/features/baixados/modelo.dart';
import 'package:heisuca/features/baixados/tela_baixados.dart';
import 'package:heisuca/features/inicio/modelo.dart';

import 'heisuca_snapshot.dart';

final _imagens = <ui.Image>[];

FazArte _cena(int n) => (context, tamanho) {
  if (_imagens.isNotEmpty) {
    return RawImage(
      image: _imagens[n % _imagens.length],
      width: tamanho.width,
      height: tamanho.height,
      fit: BoxFit.cover,
    );
  }
  final matiz = (n * 67) % 360.0;
  return DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          HSLColor.fromAHSL(1, matiz, .35, .62).toColor(),
          HSLColor.fromAHSL(1, (matiz + 40) % 360, .30, .22).toColor(),
        ],
      ),
    ),
    child: SizedBox.fromSize(size: tamanho),
  );
};

ItemBaixado _ep(int n, String titulo, EstadoDaBaixa estado, {bool visto = false, int progresso = 0, String? numero}) =>
    ItemBaixado(
      chave: '$titulo$n',
      titulo: titulo,
      numero: numero ?? '$n',
      estado: estado,
      visto: visto,
      progresso: progresso,
      arte: _cena(n + 2),
      aoAssistir: () {},
      aoPausar: () {},
      aoRetomar: () {},
      aoApagar: () {},
    );

GrupoBaixado _serie({String titulo = 'Frieren e a Jornada para o Além', List<ItemBaixado>? itens}) => GrupoBaixado(
  chave: titulo,
  titulo: titulo,
  serie: true,
  bytes: 5 << 30,
  manter: 3,
  aoManter: (_) {},
  aoApagarVistos: () {},
  arte: _cena(1),
  itens:
      itens ??
      [
        _ep(1, 'O fim da jornada', EstadoDaBaixa.pronto, visto: true),
        _ep(2, 'Não precisava ser magia', EstadoDaBaixa.pronto),
        _ep(3, 'Magia de matar', EstadoDaBaixa.baixando, progresso: 42),
        _ep(4, 'A terra onde as almas descansam', EstadoDaBaixa.interrompido, progresso: 10),
        _ep(5, 'Fantasmas dos mortos', EstadoDaBaixa.esperando),
        _ep(6, 'O herói da vila', EstadoDaBaixa.pausado, progresso: 61),
      ],
);

GrupoBaixado _filme(String titulo, EstadoDaBaixa estado, {int progresso = 0, FazArte? arte}) => GrupoBaixado(
  chave: titulo,
  titulo: titulo,
  serie: false,
  bytes: 2400 << 20,
  arte: arte,
  itens: [_ep(1, titulo, estado, progresso: progresso)],
);

void main() {
  const comprido = 'As Extraordinárias Aventuras de uma Família Inteira Perdida entre Dois Mundos: O Retorno';
  final normal = [
    _serie(),
    _filme('Whiplash: Em Busca da Perfeição', EstadoDaBaixa.pronto, arte: _cena(2)),
    _filme('Soul', EstadoDaBaixa.baixando, progresso: 35, arte: _cena(0)),
  ];
  final ruim = [
    _serie(
      titulo: comprido,
      itens: [
        _ep(1, comprido, EstadoDaBaixa.interrompido, progresso: 3, numero: 'T12:E104'),
        _ep(2, 'Episódio 105', EstadoDaBaixa.esperando, numero: 'T12:E105'),
      ],
    ),
    _filme('Eu', EstadoDaBaixa.interrompido, progresso: 9),
  ];
  const celular = Size(412, 914);
  final fotos = <String, (Size, double, List<GrupoBaixado>, bool)>{
    'normal': (celular, 1, normal, false),
    'editando': (celular, 1, normal, true),
    'ruim': (celular, 1, ruim, false),
    'vazio': (celular, 1, const [], false),
    'um_filme': (celular, 1, [normal[1]], false),
    'letra130': (celular, 1.3, normal, false),
    'baixa': (const Size(360, 640), 1, normal, false),
    'baixa_ruim130': (const Size(360, 640), 1.3, ruim, true),
    'deitada': (const Size(914, 412), 1, normal, false),
    'mini': (const Size(640, 320), 1, normal, false),
    'pagina': (celular, 1, normal, false),
    'pagina_baixa130': (const Size(360, 640), 1.3, ruim, true),
  };

  for (final MapEntry(key: nome, value: (tamanho, letra, grupos, editar)) in fotos.entries) {
    testWidgets('baixados $nome', (tester) async {
      await heisucaLoadFonts();
      final pasta = Platform.environment['HEISUCA_ARTE'];
      if (pasta != null && _imagens.isEmpty) {
        await tester.runAsync(() async {
          final arquivos = Directory(pasta).listSync().whereType<File>().where((f) => f.path.endsWith('.jpg')).toList()
            ..sort((a, b) => a.path.compareTo(b.path));
          for (final arquivo in arquivos) {
            final codec = await ui.instantiateImageCodec(await arquivo.readAsBytes());
            _imagens.add((await codec.getNextFrame()).image);
          }
        });
      }
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = tamanho;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: TemaHeisuca.shikkoku.paraMaterial(),
          home: MediaQuery(
            data: MediaQueryData(size: tamanho, textScaler: TextScaler.linear(letra)),
            child: Scaffold(
              body: TelaBaixados(
                grupos: grupos,
                totalBytes: grupos.fold(0, (s, g) => s + g.bytes),
                livres: 48 << 30,
                aoExplorar: () {},
                aoVoltar: nome.startsWith('pagina') ? () {} : null,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (editar) {
        await tester.tap(find.text('Editar'));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/baixados_$nome.png'));
    }, skip: !heisucaSnapshotEnabled);
  }
}
