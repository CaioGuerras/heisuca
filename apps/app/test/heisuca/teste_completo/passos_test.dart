import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/heisuca/teste_completo/passos.dart';
import 'package:heisuca/heisuca/teste_completo/piloto.dart';
import 'package:heisuca/heisuca/teste_completo/roteiro.dart';

import 'piloto_falso.dart';

void main() {
  /// Roda o teste completo inteiro com o relógio de mentira.
  Roteiro rodar(PilotoFalso piloto) {
    final roteiro = Roteiro(passos: passosDoTeste(piloto), preparar: piloto.preparar, encerrar: piloto.encerrar);
    fakeAsync((tempo) {
      roteiro.rodar();
      tempo.elapse(const Duration(minutes: 20));
    });
    expect(roteiro.ocupado, isFalse);
    return roteiro;
  }

  ResultadoDoPasso doPasso(Roteiro roteiro, String nome) => roteiro.resultados.singleWhere((r) => r.nome == nome);

  /// Só o passo [nome] falha, com [motivo]; os outros dão certo.
  void soFalha(PilotoFalso piloto, String nome, String motivo) {
    final roteiro = rodar(piloto);
    expect(doPasso(roteiro, nome).motivo, motivo);
    expect(
      [
        for (final r in roteiro.resultados)
          if (r.estado != EstadoDoPasso.passou) r.nome,
      ],
      [nome],
    );
  }

  void soPula(PilotoFalso piloto, Map<String, String> motivos) {
    final roteiro = rodar(piloto);
    expect({
      for (final r in roteiro.resultados)
        if (r.estado == EstadoDoPasso.pulado) r.nome: r.motivo,
    }, motivos);
    expect(roteiro.resultados.where((r) => r.estado == EstadoDoPasso.falhou), isEmpty);
  }

  test('com o app bom, os 10 passos dão certo', () {
    final piloto = PilotoFalso();
    final roteiro = rodar(piloto);
    expect(roteiro.relatorio(), isNot(contains('FALHOU')));
    expect(roteiro.resumo, '10 de 10 deram certo');
    expect(piloto.feitos.first, 'preparar');
    expect(piloto.feitos.last, 'encerrar');
    expect(piloto.feitos.where((f) => f == 'encerrar'), hasLength(1));
  });

  test('as notas dizem o que foi medido', () {
    final roteiro = rodar(PilotoFalso());
    expect(doPasso(roteiro, 'Servidores respondem').notas, ['2 de 2 responderam', 'o mais lento em 0,8 s']);
    expect(doPasso(roteiro, 'Início e abas').notas, ['4 abas']);
    expect(doPasso(roteiro, 'Temporadas de uma série').notas, ['3 temporadas', '12 episódios na que foi aberta']);
    expect(doPasso(roteiro, 'Áudio e legenda').notas, contains('áudios: 2, legendas: 5'));
    expect(doPasso(roteiro, 'Fluidez por 20 segundos').notas, ['1200 quadros, 3 travadas']);
  });

  const noAr = ServidorSondado(nome: 'Acervo', tempo: Duration(milliseconds: 300));

  test('servidor que não responde é apontado, com a contagem', () {
    final piloto = PilotoFalso()..servidores = const [noAr, ServidorSondado(nome: 'Cinemateca')];
    final passo = doPasso(rodar(piloto), 'Servidores respondem');
    expect(passo.estado, EstadoDoPasso.falhou);
    expect(passo.notas, contains('1 de 2 responderam'));
    expect(passo.motivo, 'há servidor que não respondeu');
    expect(passo.soNaTela, ['sem resposta: Cinemateca']);
  });

  test('servidor compartilhado que está desligado é anotado, e o app não leva a culpa', () {
    const desligado = ServidorSondado(nome: 'Cinemateca', compartilhado: true);
    final roteiro = rodar(PilotoFalso()..servidores = const [noAr, desligado]);
    final passo = doPasso(roteiro, 'Servidores respondem');
    expect(passo.estado, EstadoDoPasso.passou);
    expect(passo.notas, ['1 de 2 responderam', 'o mais lento em 0,3 s', '1 compartilhado com você não respondeu']);
    expect(passo.soNaTela, ['sem resposta: Cinemateca']);
    // O texto copiado sai do aparelho: o nome do servidor de outra pessoa não vai junto.
    expect(roteiro.relatorio(), isNot(contains('Cinemateca')));

    final dois = rodar(PilotoFalso()..servidores = const [noAr, desligado, desligado]);
    expect(doPasso(dois, 'Servidores respondem').notas, contains('2 compartilhados com você não responderam'));
  });

  test('se nenhum servidor responde, o passo falha mesmo que todos sejam compartilhados', () {
    soFalha(
      PilotoFalso()..servidores = const [ServidorSondado(nome: 'Cinemateca', compartilhado: true)],
      'Servidores respondem',
      'nenhum servidor respondeu',
    );
  });

  test('nenhum servidor conectado', () {
    soFalha(PilotoFalso()..servidores = const [], 'Servidores respondem', 'nenhum servidor conectado');
  });

  test('aba que não aceita o toque', () {
    soFalha(PilotoFalso()..surdos.add('aba 2'), 'Início e abas', 'a aba 3 não aceitou o toque');
  });

  test('título que não aceita o toque', () {
    soFalha(PilotoFalso()..surdos.add('cartão'), 'Abrir um título e voltar', 'nenhum título do Início aceitou o toque');
  });

  test('temporada que não muda', () {
    soFalha(PilotoFalso()..temporadaMuda = false, 'Temporadas de uma série', 'a temporada não mudou');
  });

  test('busca que não acha', () {
    soFalha(PilotoFalso()..buscaAcha = false, 'Busca', 'a busca não achou um título que está no Início');
  });

  test('vídeo que mostra a imagem e não anda', () {
    final roteiro = rodar(PilotoFalso()..videoAnda = false);
    for (final nome in ['Assistir, pausar e avançar', 'Áudio e legenda', 'Vídeo baixado']) {
      expect(doPasso(roteiro, nome).motivo, 'a imagem apareceu, mas o vídeo não anda');
    }
    expect(doPasso(roteiro, 'Girar a tela').estado, EstadoDoPasso.passou);
  });

  test('vídeo que nunca começa', () {
    final roteiro = rodar(PilotoFalso()..imagemVem = false);
    expect(doPasso(roteiro, 'Assistir, pausar e avançar').motivo, 'o vídeo não começou em 40 s');
    expect(doPasso(roteiro, 'Girar a tela').estado, EstadoDoPasso.passou);
  });

  test('círculo que demora a sair da frente do vídeo pronto vira nota', () {
    final passo = doPasso(rodar(PilotoFalso()..circulo = const Duration(seconds: 3)), 'Assistir, pausar e avançar');
    expect(passo.estado, EstadoDoPasso.passou);
    expect(passo.notas, contains('o círculo cobriu o vídeo pronto por 3 s'));
  });

  test('pausa que não segura o vídeo', () {
    soFalha(PilotoFalso()..pausaDeVerdade = false, 'Assistir, pausar e avançar', 'pausado, o vídeo continuou andando');
  });

  test('avançar que não avança', () {
    soFalha(PilotoFalso()..avancaDeVerdade = false, 'Assistir, pausar e avançar', 'o botão de avançar não avançou');
  });

  test('vídeo baixado que toca pela internet', () {
    soFalha(PilotoFalso()..baixadoVemDoAparelho = false, 'Vídeo baixado', 'o vídeo baixado tocou pela internet');
  });

  test('tela que não gira volta a ficar em pé', () {
    final piloto = PilotoFalso()..giraDeVerdade = false;
    soFalha(piloto, 'Girar a tela', 'a tela não deitou');
    expect(piloto.feitos, contains('levantar'));
  });

  test('medida sem nenhum quadro não vale', () {
    soFalha(PilotoFalso()..quadrosMedidos = 0, 'Fluidez por 20 segundos', 'o aparelho não informou os quadros');
  });

  test('o que a pessoa não tem é pulado, não reprovado', () {
    soPula(PilotoFalso()..serie = null, {
      'Temporadas de uma série': 'nenhuma série com mais de uma temporada foi encontrada',
    });
    soPula(PilotoFalso()..temBaixado = false, {'Vídeo baixado': 'nada baixado neste aparelho'});
    soPula(PilotoFalso()..podeGirar = false, {'Girar a tela': 'tela grande não gira a pedido do app'});
    soPula(PilotoFalso()..usaPlayerDeFora = true, {
      for (final nome in ['Assistir, pausar e avançar', 'Áudio e legenda', 'Vídeo baixado'])
        nome: 'os vídeos abrem em outro app, pela sua configuração',
    });
  });

  test('erro por dentro reprova o passo em que apareceu, só com o tipo', () {
    final piloto = PilotoFalso()..erros = ['FlutterError', 'FlutterError'];
    final roteiro = rodar(piloto);
    final primeiro = roteiro.resultados.first;
    expect(primeiro.motivo, 'o app acusou erro por dentro');
    expect(primeiro.notas, contains('erros internos: 2 (FlutterError)'));
    expect(roteiro.resultados.skip(1).map((r) => r.estado), everyElement(EstadoDoPasso.passou));
  });

  test('app preso numa tela: todo passo que parte do Início diz isso', () {
    final piloto = PilotoFalso()
      ..voltarFunciona = false
      ..tocarAba(2);
    final roteiro = rodar(piloto);
    expect(roteiro.resultados.first.estado, EstadoDoPasso.passou);
    expect(roteiro.resultados.skip(1).map((r) => r.motivo).toSet(), {'o app não voltou ao Início'});
  });
}
