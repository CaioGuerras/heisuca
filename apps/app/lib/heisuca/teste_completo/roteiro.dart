import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

enum EstadoDoPasso { naoRodou, rodando, passou, falhou, pulado }

enum FaseDoRoteiro { parado, rodando, encerrando, terminado, interrompido }

/// Uma parte do teste: [corpo] mexe no app e confere o que aconteceu.
class Passo {
  const Passo({required this.nome, required this.corpo, this.limite = const Duration(seconds: 60)});

  final String nome;
  final Future<void> Function(Execucao e) corpo;

  /// Quanto o passo inteiro pode durar. Um pedido que nunca responde não prende o teste.
  final Duration limite;
}

/// O que aconteceu num passo. Nem [notas] nem [motivo] levam nome de título, de pessoa ou de servidor: eles vão no
/// relatório que a pessoa copia. O que tem nome fica em [soNaTela].
class ResultadoDoPasso {
  const ResultadoDoPasso({
    required this.nome,
    this.estado = EstadoDoPasso.naoRodou,
    this.notas = const [],
    this.soNaTela = const [],
    this.motivo,
    this.duracao = Duration.zero,
  });

  final String nome;
  final EstadoDoPasso estado;
  final List<String> notas;

  /// O que só quem está com o aparelho vê. Fora do relatório copiado.
  final List<String> soNaTela;
  final String? motivo;
  final Duration duracao;

  String get _linha {
    final detalhes = [...notas, ?motivo].map((d) => ' · $d').join();
    final tempo = ' (${duracao.inSeconds} s)';
    return switch (estado) {
      EstadoDoPasso.passou => 'OK: $nome$tempo$detalhes',
      EstadoDoPasso.falhou => 'FALHOU: $nome$tempo$detalhes',
      EstadoDoPasso.pulado => 'PULADO: $nome$detalhes',
      EstadoDoPasso.naoRodou || EstadoDoPasso.rodando => 'NÃO RODOU: $nome',
    };
  }
}

class _Falhou implements Exception {
  const _Falhou(this.motivo);
  final String motivo;
}

class _Pulou implements Exception {
  const _Pulou(this.motivo);
  final String motivo;
}

/// O passo já foi largado (interrompido ou fora do limite): o que sobrou dele para aqui.
class _Largado implements Exception {
  const _Largado();
}

/// O que um passo usa para esperar, conferir e anotar.
class Execucao {
  static const _intervalo = Duration(milliseconds: 100);

  final _notas = <String>[];
  final _soNaTela = <String>[];
  bool _vale = true;

  /// Falso depois que o passo foi interrompido ou passou do limite.
  bool get vale => _vale;

  void _conferirSeVale() {
    if (!_vale) throw const _Largado();
  }

  void nota(String texto) {
    _conferirSeVale();
    _notas.add(texto);
  }

  /// Como [nota], para o que tem nome: aparece na tela e não vai no relatório copiado.
  void notaSoNaTela(String texto) {
    _conferirSeVale();
    _soNaTela.add(texto);
  }

  void conferir(bool certo, String motivo) {
    _conferirSeVale();
    if (!certo) throw _Falhou(motivo);
  }

  Never pular(String motivo) {
    _conferirSeVale();
    throw _Pulou(motivo);
  }

  /// Espera [condicao] valer; se o [prazo] passar, o passo falha com [motivo].
  Future<void> esperar(bool Function() condicao, String motivo, {Duration prazo = const Duration(seconds: 15)}) async {
    final passou = clock.stopwatch()..start();
    while (true) {
      _conferirSeVale();
      if (condicao()) return;
      if (passou.elapsed >= prazo) throw _Falhou(motivo);
      await Future<void>.delayed(_intervalo);
    }
  }

  /// Espera um pedido ao app. Se o passo foi largado enquanto ele não vinha, o passo para aqui.
  Future<T> aguardar<T>(Future<T> pedido) async {
    final resposta = await pedido;
    _conferirSeVale();
    return resposta;
  }

  /// Pausa que acaba logo quando o teste é interrompido.
  Future<void> dormir(Duration tempo) async {
    final passou = clock.stopwatch()..start();
    while (passou.elapsed < tempo) {
      _conferirSeVale();
      await Future<void>.delayed(_intervalo);
    }
    _conferirSeVale();
  }
}

/// Roda os passos do teste automático, um de cada vez, e guarda o resultado para a tela.
///
/// Não conhece tela nem servidor. [preparar] roda antes do primeiro passo; [encerrar] devolve o app como estava e
/// roda sempre, também depois de interromper.
class Roteiro extends ChangeNotifier {
  Roteiro({required this.passos, required this.encerrar, this.preparar});

  final List<Passo> passos;
  final void Function()? preparar;
  final Future<void> Function() encerrar;

  /// Quanto se espera um passo largado desfazer o que fez (voltar a tela em pé, por exemplo).
  static const _paraDesfazer = Duration(milliseconds: 500);

  FaseDoRoteiro _fase = FaseDoRoteiro.parado;
  late List<ResultadoDoPasso> _resultados = _emBranco();
  int _atual = 0;
  bool _encerrouBem = true;
  Duration _duracao = Duration.zero;
  Completer<void>? _interrupcao;

  FaseDoRoteiro get fase => _fase;
  List<ResultadoDoPasso> get resultados => List.unmodifiable(_resultados);

  /// O passo que está rodando, ou o último que rodou.
  int get atual => _atual;
  bool get encerrouBem => _encerrouBem;

  /// Quanto o último teste levou, do primeiro passo até o app voltar ao normal.
  Duration get duracao => _duracao;
  bool get ocupado => _fase == FaseDoRoteiro.rodando || _fase == FaseDoRoteiro.encerrando;

  List<ResultadoDoPasso> _emBranco() => [for (final p in passos) ResultadoDoPasso(nome: p.nome)];

  /// Pedido durante outro teste, ou antes de ele acabar de encerrar, não faz nada.
  Future<void> rodar() async {
    if (ocupado) return;
    preparar?.call();
    final levou = clock.stopwatch()..start();
    final interrupcao = _interrupcao = Completer<void>();
    _resultados = _emBranco();
    _encerrouBem = true;
    _fase = FaseDoRoteiro.rodando;
    for (var i = 0; i < passos.length && !interrupcao.isCompleted; i++) {
      _atual = i;
      _resultados[i] = ResultadoDoPasso(nome: passos[i].nome, estado: EstadoDoPasso.rodando);
      notifyListeners();
      _resultados[i] = await _rodarPasso(passos[i], interrupcao.future);
    }
    _fase = FaseDoRoteiro.encerrando;
    notifyListeners();
    try {
      await encerrar();
    } catch (_) {
      _encerrouBem = false;
    }
    _duracao = levou.elapsed;
    _fase = interrupcao.isCompleted ? FaseDoRoteiro.interrompido : FaseDoRoteiro.terminado;
    notifyListeners();
  }

  /// Para no passo atual. O encerramento ainda roda.
  void interromper() {
    final interrupcao = _interrupcao;
    if (_fase != FaseDoRoteiro.rodando || interrupcao == null || interrupcao.isCompleted) return;
    interrupcao.complete();
  }

  Future<ResultadoDoPasso> _rodarPasso(Passo passo, Future<void> interrupcao) async {
    final execucao = Execucao();
    final passou = clock.stopwatch()..start();
    ResultadoDoPasso resultado(EstadoDoPasso estado, [String? motivo]) => ResultadoDoPasso(
      nome: passo.nome,
      estado: estado,
      notas: List.of(execucao._notas),
      soNaTela: List.of(execucao._soNaTela),
      motivo: motivo,
      duracao: passou.elapsed,
    );

    Future<ResultadoDoPasso> corpo() async {
      try {
        await passo.corpo(execucao);
        return resultado(EstadoDoPasso.passou);
      } on _Falhou catch (e) {
        return resultado(EstadoDoPasso.falhou, e.motivo);
      } on _Pulou catch (e) {
        return resultado(EstadoDoPasso.pulado, e.motivo);
      } on _Largado {
        return resultado(EstadoDoPasso.naoRodou);
      } catch (e) {
        // A mensagem do erro pode citar título, endereço ou conta: só o tipo vai para o resultado.
        return resultado(EstadoDoPasso.falhou, 'erro inesperado (${e.runtimeType})');
      }
    }

    final fim = Completer<ResultadoDoPasso>();
    void terminar(ResultadoDoPasso r) {
      if (!fim.isCompleted) fim.complete(r);
    }

    final limite = Timer(
      passo.limite,
      () => terminar(resultado(EstadoDoPasso.falhou, 'passou de ${passo.limite.inSeconds} s sem terminar')),
    );
    unawaited(interrupcao.then((_) => terminar(ResultadoDoPasso(nome: passo.nome))));
    final acabou = corpo().then(terminar);
    final r = await fim.future;
    limite.cancel();
    execucao._vale = false;
    await acabou.timeout(_paraDesfazer, onTimeout: () {});
    return r;
  }

  int _quantos(EstadoDoPasso estado) => _resultados.where((r) => r.estado == estado).length;

  String get resumo {
    if (_fase == FaseDoRoteiro.interrompido) return 'Interrompido no passo ${_atual + 1} de ${passos.length}';
    final certos = _quantos(EstadoDoPasso.passou);
    final pulados = _quantos(EstadoDoPasso.pulado);
    return [
      '$certos de ${passos.length - pulados} ${certos == 1 ? 'deu' : 'deram'} certo',
      if (pulados > 0) '$pulados ${pulados == 1 ? 'pulado' : 'pulados'}',
    ].join(', ');
  }

  /// O resultado em texto, para o diagnóstico que a pessoa manda.
  String relatorio() => [
    'Teste completo: $resumo',
    for (final (i, r) in _resultados.indexed) '${i + 1}. ${r._linha}',
    if (!_encerrouBem) 'Atenção: o teste não conseguiu devolver o app como estava.',
  ].join('\n');
}
