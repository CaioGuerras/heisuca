import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/heisuca/teste_completo/roteiro.dart';

void main() {
  Passo passo(String nome, Future<void> Function(Execucao e) corpo, {Duration? limite}) =>
      Passo(nome: nome, corpo: corpo, limite: limite ?? const Duration(seconds: 60));

  test('roda os passos em ordem e guarda as notas de cada um', () async {
    final ordem = <String>[];
    final roteiro = Roteiro(
      passos: [
        passo('Início', (e) async {
          ordem.add('1');
          e.nota('5 fileiras');
        }),
        passo('Busca', (e) async => ordem.add('2')),
      ],
      encerrar: () async => ordem.add('fim'),
    );
    await roteiro.rodar();
    expect(ordem, ['1', '2', 'fim']);
    expect(roteiro.fase, FaseDoRoteiro.terminado);
    expect(roteiro.resultados.map((r) => r.estado), everyElement(EstadoDoPasso.passou));
    expect(roteiro.resultados.first.notas, ['5 fileiras']);
    expect(roteiro.resumo, '2 de 2 deram certo');
  });

  test('passo que falha não impede os outros, e diz o que faltou', () async {
    final roteiro = Roteiro(
      passos: [
        passo('Abrir um título', (e) async => e.conferir(false, 'o cartão não abriu')),
        passo('Quebrou', (e) async => throw StateError('nome do filme')),
        passo('Busca', (e) async {}),
      ],
      encerrar: () async {},
    );
    await roteiro.rodar();
    expect(roteiro.resultados[0].estado, EstadoDoPasso.falhou);
    expect(roteiro.resultados[0].motivo, 'o cartão não abriu');
    // O erro do próprio app pode citar o que a pessoa assiste: vai só o tipo.
    expect(roteiro.resultados[1].motivo, 'erro inesperado (StateError)');
    expect(roteiro.resultados[2].estado, EstadoDoPasso.passou);
    expect(roteiro.resumo, '1 de 3 deu certo');
  });

  test('passo pulado não conta como erro nem como acerto', () async {
    final roteiro = Roteiro(
      passos: [
        passo('Baixado sem internet', (e) async => e.pular('nada baixado neste aparelho')),
        passo('Busca', (e) async {}),
      ],
      encerrar: () async {},
    );
    await roteiro.rodar();
    expect(roteiro.resultados.first.estado, EstadoDoPasso.pulado);
    expect(roteiro.resultados.first.motivo, 'nada baixado neste aparelho');
    expect(roteiro.resumo, '1 de 1 deu certo, 1 pulado');
  });

  test('esperar vê a condição assim que ela vale e falha no prazo', () {
    fakeAsync((async) {
      var pronto = false;
      final roteiro = Roteiro(
        passos: [
          passo('Abre', (e) => e.esperar(() => pronto, 'o Início não abriu')),
          passo('Nunca', (e) => e.esperar(() => false, 'a Busca não abriu', prazo: const Duration(seconds: 5))),
        ],
        encerrar: () async {},
      );
      unawaited(roteiro.rodar());
      async.elapse(const Duration(seconds: 1));
      expect(roteiro.atual, 0);
      pronto = true;
      async.elapse(const Duration(milliseconds: 200));
      expect(roteiro.atual, 1);
      async.elapse(const Duration(seconds: 6));
      expect(roteiro.fase, FaseDoRoteiro.terminado);
      expect(roteiro.resultados[1].motivo, 'a Busca não abriu');
    });
  });

  test('interromper para no meio de uma espera, encerra e deixa o resto sem rodar', () {
    fakeAsync((async) {
      final ordem = <String>[];
      final roteiro = Roteiro(
        passos: [
          passo('Fluidez', (e) => e.dormir(const Duration(seconds: 20))),
          passo('Busca', (e) async => ordem.add('busca')),
        ],
        encerrar: () async => ordem.add('fim'),
      );
      unawaited(roteiro.rodar());
      async.elapse(const Duration(seconds: 3));
      roteiro.interromper();
      async.elapse(const Duration(milliseconds: 200));
      expect(ordem, ['fim']);
      expect(roteiro.fase, FaseDoRoteiro.interrompido);
      expect(roteiro.resultados.map((r) => r.estado), everyElement(EstadoDoPasso.naoRodou));
      expect(roteiro.resumo, 'Interrompido no passo 1 de 2');
    });
  });

  test('interromper espera o passo desfazer o que fez antes de encerrar', () {
    fakeAsync((async) {
      final ordem = <String>[];
      final roteiro = Roteiro(
        passos: [
          passo('Girar', (e) async {
            try {
              await e.dormir(const Duration(seconds: 20));
            } finally {
              ordem.add('de volta em pé');
            }
          }),
        ],
        encerrar: () async => ordem.add('fim'),
      );
      unawaited(roteiro.rodar());
      async.elapse(const Duration(milliseconds: 3050));
      roteiro.interromper();
      async.elapse(const Duration(seconds: 1));
      expect(ordem, ['de volta em pé', 'fim']);
      expect(roteiro.fase, FaseDoRoteiro.interrompido);
    });
  });

  test('interromper não espera para sempre por um passo que não responde', () {
    fakeAsync((async) {
      final roteiro = Roteiro(passos: [passo('Preso', (e) => Completer<void>().future)], encerrar: () async {});
      unawaited(roteiro.rodar());
      async.elapse(const Duration(seconds: 3));
      roteiro.interromper();
      async.elapse(const Duration(seconds: 1));
      expect(roteiro.fase, FaseDoRoteiro.interrompido);
    });
  });

  test('passo preso num trabalho que não responde cai no limite', () {
    fakeAsync((async) {
      final roteiro = Roteiro(
        passos: [passo('Preso', (e) => Completer<void>().future, limite: const Duration(seconds: 30))],
        encerrar: () async {},
      );
      unawaited(roteiro.rodar());
      async.elapse(const Duration(seconds: 32));
      expect(roteiro.fase, FaseDoRoteiro.terminado);
      expect(roteiro.resultados.single.motivo, 'passou de 30 s sem terminar');
    });
  });

  test('passo que estourou o limite não segue mexendo no app', () {
    fakeAsync((async) {
      final ordem = <String>[];
      final trava = Completer<void>();
      final roteiro = Roteiro(
        passos: [
          passo('Preso', (e) async {
            await trava.future;
            await e.dormir(const Duration(seconds: 1));
            ordem.add('passo velho');
          }, limite: const Duration(seconds: 30)),
          passo('Longo', (e) => e.dormir(const Duration(seconds: 20))),
        ],
        encerrar: () async => ordem.add('fim'),
      );
      unawaited(roteiro.rodar());
      async.elapse(const Duration(seconds: 31));
      trava.complete();
      async.elapse(const Duration(seconds: 30));
      expect(ordem, ['fim']);
      expect(roteiro.resultados[1].estado, EstadoDoPasso.passou);
    });
  });

  test('novo teste só começa depois do encerramento do anterior', () {
    fakeAsync((async) {
      var voltas = 0;
      final fim = Completer<void>();
      final roteiro = Roteiro(passos: [passo('Um', (e) async => voltas++)], encerrar: () => fim.future);
      unawaited(roteiro.rodar());
      async.flushMicrotasks();
      expect(roteiro.fase, FaseDoRoteiro.encerrando);
      unawaited(roteiro.rodar());
      async.flushMicrotasks();
      expect(voltas, 1);
      fim.complete();
      async.flushMicrotasks();
      expect(roteiro.fase, FaseDoRoteiro.terminado);
      unawaited(roteiro.rodar());
      async.flushMicrotasks();
      expect(voltas, 2);
    });
  });

  test('encerramento que falha aparece no resultado', () async {
    final roteiro = Roteiro(passos: [passo('Um', (e) async {})], encerrar: () async => throw StateError('x'));
    await roteiro.rodar();
    expect(roteiro.fase, FaseDoRoteiro.terminado);
    expect(roteiro.encerrouBem, isFalse);
    expect(roteiro.relatorio(), contains('Atenção: o teste não conseguiu devolver o app como estava.'));
  });

  test('relatório traz o resumo, uma linha por passo e as notas', () async {
    final roteiro = Roteiro(
      passos: [
        passo('Início', (e) async => e.nota('5 fileiras')),
        passo('Busca', (e) async => e.conferir(false, 'nenhum resultado')),
        passo('Baixado sem internet', (e) async => e.pular('nada baixado')),
      ],
      encerrar: () async {},
    );
    await roteiro.rodar();
    expect(roteiro.relatorio(), '''
Teste completo: 1 de 2 deu certo, 1 pulado
1. OK: Início (0 s) · 5 fileiras
2. FALHOU: Busca (0 s) · nenhum resultado
3. PULADO: Baixado sem internet · nada baixado''');
  });
}
