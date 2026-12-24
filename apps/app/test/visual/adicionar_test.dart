// Adicionar servidor no celular, com dados de exemplo.
//   HEISUCA_SNAPSHOT=1 flutter test test/visual/adicionar_test.dart --update-goldens
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/design/tema.dart';
import 'package:heisuca/features/adicionar/tela_adicionar.dart';

import 'heisuca_snapshot.dart';

ServidorAchado _achado(String nome, {bool usado = false}) =>
    ServidorAchado(chave: nome, nome: nome, jaUsado: usado, aoConectar: () {});

Widget _endereco(
  WidgetTester tester, {
  String texto = '',
  String? erro,
  bool procurando = false,
  bool foco = false,
  List<ServidorAchado>? achados,
}) {
  final no = FocusNode();
  addTearDown(no.dispose);
  final controle = TextEditingController(text: texto);
  addTearDown(controle.dispose);
  if (foco) WidgetsBinding.instance.addPostFrameCallback((_) => no.requestFocus());
  return EtapaDoEndereco(
    endereco: controle,
    foco: no,
    procurando: procurando,
    erro: erro,
    achados: achados ?? [_achado('Sala')],
    outros: [
      OutroJeito(titulo: 'Entrar com a conta Plex', aoTocar: () {}),
      OutroJeito(titulo: 'Usar a conexão de outro perfil', aoTocar: () {}),
    ],
    aoMudar: () {},
    aoContinuar: () {},
    aoVoltar: () {},
  );
}

Widget _conta(WidgetTester tester, {String servidor = 'Sala', String? erro, bool quickConnect = true}) {
  final nos = [FocusNode(), FocusNode()];
  final textos = [TextEditingController(text: 'ana'), TextEditingController(text: 'segredo')];
  for (final no in nos) {
    addTearDown(no.dispose);
  }
  for (final texto in textos) {
    addTearDown(texto.dispose);
  }
  return EtapaDaConta(
    servidor: servidor,
    produto: 'Jellyfin 10.11.2',
    usuario: textos[0],
    senha: textos[1],
    focoDoUsuario: nos[0],
    focoDaSenha: nos[1],
    senhaVisivel: false,
    ocupado: false,
    erro: erro,
    aoMudar: () {},
    aoMostrarSenha: () {},
    aoEntrar: () {},
    aoTrocar: () {},
    aoVoltar: () {},
    aoUsarOutroAparelho: quickConnect ? () {} : null,
  );
}

void main() {
  Future<void> foto(
    WidgetTester tester,
    String nome,
    Widget tela, {
    Size tamanho = const Size(412, 914),
    double letra = 1,
  }) async {
    await tester.runAsync(heisucaLoadFonts);
    tester.view.physicalSize = tamanho * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: TemaHeisuca.shikkoku.paraMaterial(),
        builder: (context, filho) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(letra)),
          child: filho!,
        ),
        home: tela,
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/adicionar_$nome.png'));
  }

  const comprido = 'Servidor de filmes e séries da casa dos avós em Paraty';
  const erro = 'Nenhum servidor Jellyfin ou Emby respondeu nesse endereço. Confira se ele está certo.';

  group('adicionar servidor', () {
    testWidgets('começo', (t) => foto(t, 'a_comeco', _endereco(t)));
    testWidgets('digitando', (t) => foto(t, 'b_digitando', _endereco(t, texto: 'filmes.example.com', foco: true)));
    testWidgets(
      'erro',
      (t) => foto(t, 'c_erro', _endereco(t, texto: 'filmes.example.com', erro: erro, achados: const [])),
    );
    testWidgets(
      'vários e nome comprido',
      (t) =>
          foto(t, 'd_varios', _endereco(t, achados: [_achado(comprido), _achado('PC', usado: true), _achado('Sala')])),
    );
    testWidgets(
      'procurando',
      (t) => foto(t, 'e_procurando', _endereco(t, texto: 'filmes.example.com', procurando: true)),
    );
    testWidgets('conta', (t) => foto(t, 'f_conta', _conta(t)));
    testWidgets(
      'conta com erro e nome comprido',
      (t) => foto(t, 'g_conta_erro', _conta(t, servidor: comprido, erro: 'Usuário ou senha incorretos.')),
    );
    testWidgets('código', (t) => foto(t, 'h_codigo', EtapaDoCodigo(codigo: '482913', erro: null, aoCancelar: () {})));
    testWidgets(
      'letra 130 %',
      (t) => foto(t, 'i_letra', _endereco(t, texto: 'filmes.example.com', achados: [_achado(comprido)]), letra: 1.3),
    );
    testWidgets(
      'celular pequeno',
      (t) => foto(t, 'j_mini', _conta(t, servidor: comprido), tamanho: const Size(360, 640), letra: 1.3),
    );
    testWidgets(
      'deitado',
      (t) => foto(t, 'k_deitado', _endereco(t, texto: 'filmes.example.com'), tamanho: const Size(914, 412)),
    );
    testWidgets(
      'código deitado',
      (t) => foto(
        t,
        'l_codigo_deitado',
        EtapaDoCodigo(codigo: '482913', erro: null, aoCancelar: () {}),
        tamanho: const Size(914, 412),
      ),
    );
  }, skip: heisucaSnapshotEnabled ? false : 'Só com HEISUCA_SNAPSHOT=1');
}
