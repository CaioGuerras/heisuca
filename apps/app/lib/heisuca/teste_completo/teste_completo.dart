import 'dart:async';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../providers/download_provider.dart';
import '../../providers/multi_server_provider.dart';
import '../../services/relatorio_de_diagnostico.dart';
import 'aviso_do_teste.dart';
import 'dedo.dart';
import 'passos.dart';
import 'piloto_do_celular.dart';
import 'resultado_do_teste.dart';
import 'roteiro.dart';

/// O teste completo só existe no "Heisuca Teste", o app separado que não vai para a loja.
bool ehOAppDeTeste(String pacote) => pacote == 'app.heisuca.player.teste.home';

Future<bool> estaNoAppDeTeste() async {
  try {
    return ehOAppDeTeste((await PackageInfo.fromPlatform()).packageName);
  } catch (_) {
    return false;
  }
}

/// O teste completo à vista da pessoa: um aviso pequeno por cima do app enquanto ele trabalha e o resultado em tela
/// cheia no fim. Tocar na tela ou sair do app para o teste.
class TesteCompleto {
  TesteCompleto({
    required this.navegador,
    required this.roteiro,
    this.descrever = descreverAparelho,
    this.telaAcesa = _telaAcesa,
    Dedo? dedo,
  }) : _dedo = dedo ?? Dedo();

  /// Lê tudo do [context] agora, porque a tela que inicia o teste se fecha logo no começo.
  factory TesteCompleto.doCelular(BuildContext context) {
    final piloto = PilotoDoCelular(
      servidores: context.read<MultiServerProvider>(),
      baixados: context.read<DownloadProvider>(),
    );
    return TesteCompleto(
      navegador: Navigator.of(context, rootNavigator: true),
      roteiro: Roteiro(passos: passosDoTeste(piloto), preparar: piloto.preparar, encerrar: piloto.encerrar),
    );
  }

  final NavigatorState navegador;
  final Roteiro roteiro;

  /// A versão do app e o aparelho, para o texto que a pessoa copia.
  final Future<String> Function() descrever;
  final Future<void> Function(bool sim) telaAcesa;
  final Dedo _dedo;

  static Future<void> _telaAcesa(bool sim) => WakelockPlus.toggle(enable: sim);

  /// Volta quando a pessoa fecha o resultado sem pedir outro teste.
  Future<void> rodar() async {
    if (roteiro.ocupado) return;
    do {
      await _rodarUmaVez();
      if (!navegador.mounted) return;
    } while (await navegador.push<bool>(
          MaterialPageRoute(
            builder: (_) => ResultadoDoTeste(roteiro: roteiro, descrever: descrever),
          ),
        ) ??
        false);
  }

  Future<void> _rodarUmaVez() async {
    final aviso = OverlayEntry(builder: (_) => AvisoDoTeste(roteiro: roteiro));
    navegador.overlay!.insert(aviso);
    final pararDeOuvir = _dedo.aoToqueDeVerdade(roteiro.interromper);
    final saida = AppLifecycleListener(onHide: roteiro.interromper);
    // Os toques do teste não contam para o Android, e o player desfaz este pedido ao fechar: por isso ele se repete.
    _pedirTela(true);
    final acesa = Timer.periodic(const Duration(seconds: 5), (_) => _pedirTela(true));
    try {
      await roteiro.rodar();
    } finally {
      acesa.cancel();
      _pedirTela(false);
      saida.dispose();
      pararDeOuvir();
      aviso
        ..remove()
        ..dispose();
    }
  }

  /// Sem a tela acesa o teste ainda roda: um erro aqui não o para.
  void _pedirTela(bool sim) => unawaited(telaAcesa(sim).catchError((Object _) {}));
}
