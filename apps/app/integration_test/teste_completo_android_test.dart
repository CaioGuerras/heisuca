// O teste completo do app (lib/heisuca/teste_completo/) rodando de verdade, num servidor de mentira que toca vídeo.
// Sem segredos, sem conta: o servidor é scripts/bancada/servidor_com_video.py, no computador que comanda o emulador.
//
// Além de os passos darem certo, confere pelo lado do servidor que o teste não deixou rastro de uso, e que esse medidor
// enxerga: depois do teste, o mesmo filme aberto do jeito normal tem de aparecer lá.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/features/inicio/ligacao.dart';
import 'package:heisuca/heisuca/heisuca_login_screen.dart';
import 'package:heisuca/heisuca/teste_completo/passos.dart';
import 'package:heisuca/heisuca/teste_completo/piloto_do_celular.dart';
import 'package:heisuca/heisuca/teste_completo/aviso_do_teste.dart';
import 'package:heisuca/heisuca/teste_completo/resultado_do_teste.dart';
import 'package:heisuca/heisuca/teste_completo/roteiro.dart';
import 'package:heisuca/heisuca/teste_completo/teste_completo.dart';
import 'package:heisuca/heisuca/teste_completo/sem_rastro.dart';
import 'package:heisuca/main.dart' as app;
import 'package:heisuca/media/ids.dart';
import 'package:heisuca/providers/download_provider.dart';
import 'package:heisuca/providers/multi_server_provider.dart';
import 'package:heisuca/utils/pointer_scroll_axis.dart';
import 'package:heisuca/utils/semantics_tree_gate.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';

import 'support/bancada_clock.dart';

const _servidor = 'http://localhost:8096';

class _Binding extends IntegrationTestWidgetsFlutterBinding with PointerScrollAxisLock, SemanticsTreeGate {
  _Binding() {
    configureBancadaFrames(this);
  }

  // Mesmo cuidado da Bancada: o app abre em debug um handle de semântica que dura a sessão.
  bool captureAppSemantics = false;
  final List<SemanticsHandle> appSemanticsHandles = [];

  @override
  SemanticsHandle ensureSemantics() {
    final handle = super.ensureSemantics();
    if (captureAppSemantics) appSemanticsHandles.add(handle);
    return handle;
  }

  void releaseAppSemantics() {
    for (final handle in appSemanticsHandles) {
      handle.dispose();
    }
    appSemanticsHandles.clear();
  }
}

/// O que o servidor recebeu até agora sobre o que foi assistido, visto ou favoritado.
Future<List<String>> _relatos() async {
  final cliente = HttpClient();
  try {
    final resposta = await (await cliente.getUrl(Uri.parse('$_servidor/bancada/relatos'))).close();
    return (jsonDecode(await resposta.transform(utf8.decoder).join()) as List).cast<String>();
  } finally {
    cliente.close();
  }
}

void main() {
  final binding = HeisucaWidgetsBinding.ensureInitialized(createBinding: _Binding.new) as _Binding;

  testWidgets('o teste completo dá certo num servidor que funciona e não deixa rastro', (tester) async {
    final errorWidgetBuilder = ErrorWidget.builder;
    final flutterErrorHandler = FlutterError.onError;
    void devolver() {
      ErrorWidget.builder = errorWidgetBuilder;
      FlutterError.onError = flutterErrorHandler;
      binding.shouldPropagateDevicePointerEvents = false;
    }

    addTearDown(devolver);
    final relato = <String, dynamic>{'testeEncerrado': false};
    binding.reportData = relato;

    Future<void> ate(bool Function() pronto, String etapa, {int segundos = 60}) async {
      relato['etapa'] = etapa;
      final limite = DateTime.now().add(Duration(seconds: segundos));
      while (!pronto()) {
        if (DateTime.now().isAfter(limite)) throw StateError('Tempo esgotado na etapa: $etapa.');
        await waitBancada(binding, const Duration(milliseconds: 250));
      }
    }

    binding.captureAppSemantics = true;
    app.main();
    await ate(() => find.byType(HeisucaLoginScreen).evaluate().isNotEmpty, 'login', segundos: 90);
    binding.captureAppSemantics = false;
    await waitBancada(binding, const Duration(seconds: 2));

    Finder campo(String nome) =>
        find.descendant(of: find.byKey(ValueKey('heisuca-login-$nome')), matching: find.byType(TextField));
    await tester.enterText(campo('server'), _servidor);
    await tester.enterText(campo('user'), 'teste');
    await tester.enterText(campo('password'), 'teste');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.ensureVisible(find.text('Iniciar sessão'));
    await tester.tap(find.text('Iniciar sessão'));
    final inicio = find.byType(LigacaoDoInicio);
    await ate(() => inicio.evaluate().isNotEmpty, 'Início', segundos: 120);

    final servidores = tester.element(inicio).read<MultiServerProvider>();
    final baixados = tester.element(inicio).read<DownloadProvider>();
    await ate(() => servidores.expectedServerIds.isNotEmpty, 'servidor conhecido');
    final servidor = servidores.getClientForServer(ServerId(servidores.expectedServerIds.first))!;
    final filme = (await servidor.fetchItem('filme'))!;
    await baixados.ensureInitialized();
    relato['etapa'] = 'pedir o vídeo baixado';
    expect(await baixados.queueDownload(filme, servidor), 1);
    await ate(() => baixados.downloadedMovies.isNotEmpty, 'vídeo baixado', segundos: 120);

    // Só daqui em diante os toques do próprio app valem: fora disso o binding de teste os descarta.
    binding.shouldPropagateDevicePointerEvents = true;
    final erros = <String>[];
    relato['erros'] = erros;
    FlutterError.onError = (detalhes) {
      if (!detalhes.silent) erros.add(detalhes.toString());
    };

    expect(await _relatos(), isEmpty, reason: 'antes do teste, nada foi assistido');
    final piloto = PilotoDoCelular(servidores: servidores, baixados: baixados);
    final roteiro = Roteiro(passos: passosDoTeste(piloto), preparar: piloto.preparar, encerrar: piloto.encerrar);
    roteiro.addListener(() => relato['etapa'] = 'passo ${roteiro.atual}');
    final navegador = Navigator.of(tester.element(inicio), rootNavigator: true);
    final fim = TesteCompleto(navegador: navegador, roteiro: roteiro).rodar();
    await ate(() => find.byType(AvisoDoTeste).evaluate().isNotEmpty, 'aviso do teste', segundos: 10);
    // Olha só a fase: procurar na árvore durante o teste pesaria na medida de fluidez.
    await ate(
      () => roteiro.fase == FaseDoRoteiro.terminado || roteiro.fase == FaseDoRoteiro.interrompido,
      'fim do teste completo',
      segundos: 600,
    );
    final resultado = find.byType(ResultadoDoTeste);
    await ate(() => resultado.evaluate().isNotEmpty, 'resultado do teste', segundos: 20);
    // A bancada fotografa a cada 4 s.
    await waitBancada(binding, const Duration(seconds: 6));
    navegador.pop();
    await fim;
    expect(roteiro.fase, FaseDoRoteiro.terminado, reason: 'o teste foi interrompido no meio');
    relato['relatorio'] = roteiro.relatorio();
    // ignore: avoid_print
    print('TESTE_COMPLETO:\n${roteiro.relatorio()}');
    relato['passos'] = [
      for (final r in roteiro.resultados)
        {
          'nome': r.nome,
          'estado': r.estado.name,
          'notas': r.notas,
          'motivo': r.motivo,
          'segundos': r.duracao.inSeconds,
        },
    ];
    relato['encerrouBem'] = roteiro.encerrouBem;
    await waitBancada(binding, const Duration(seconds: 3));
    final doTeste = await _relatos();
    relato['relatosDoTeste'] = doTeste;

    // O medidor enxerga? O mesmo filme, do jeito normal, tem de ser contado.
    relato['etapa'] = 'assistir do jeito normal';
    final normal = await piloto.acharFilme();
    piloto.abrirTitulo(normal!);
    await ate(() => piloto.tituloPronto, 'página do filme');
    await ate(piloto.tocarAssistir, 'botão Assistir');
    await ate(() => piloto.imagemNaTela, 'vídeo do jeito normal');
    await waitBancada(binding, const Duration(seconds: 12));
    piloto.voltar();
    await ate(() => !piloto.videoAberto, 'fechar o vídeo');
    await waitBancada(binding, const Duration(seconds: 3));
    final normais = await _relatos();
    relato['relatosDoJeitoNormal'] = normais.skip(doTeste.length).toList();

    relato['testeEncerrado'] = true;
    await tester.pumpWidget(const SizedBox.shrink());
    await waitBancada(binding, const Duration(seconds: 1));
    binding.releaseAppSemantics();
    devolver();

    expect(
      [
        for (final r in roteiro.resultados)
          // Quem pode pular o quê depende do aparelho: a bancada confere em teste_completo.py.
          if (r.estado != EstadoDoPasso.passou && r.estado != EstadoDoPasso.pulado) '${r.nome}: ${r.motivo}',
      ],
      isEmpty,
      reason: roteiro.relatorio(),
    );
    expect(roteiro.encerrouBem, isTrue);
    expect(SemRastro.ativo, isFalse);
    expect(doTeste, isEmpty, reason: 'o teste completo contou ao servidor o que assistiu');
    expect(normais, isNotEmpty, reason: 'o servidor de mentira não viu nem o filme aberto do jeito normal');
    expect(erros, isEmpty, reason: 'o app mostrou erro de tela durante o teste');
  }, timeout: const Timeout(Duration(minutes: 18)));
}
