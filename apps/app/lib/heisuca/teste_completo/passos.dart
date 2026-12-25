import 'package:clock/clock.dart';

import 'piloto.dart';
import 'roteiro.dart';

/// Os passos do teste completo, na ordem em que rodam. Cada um parte do Início e não depende do anterior.
///
/// As notas e os motivos vão no resultado que a pessoa copia: nunca levam nome de título, pessoa ou servidor.
List<Passo> passosDoTeste(PilotoDoApp p) {
  Passo passo(
    String nome,
    Future<void> Function(Execucao e) corpo, {
    Duration limite = const Duration(seconds: 90),
    bool doInicio = true,
  }) => Passo(
    nome: nome,
    limite: limite,
    corpo: (e) async {
      var erros = const <String>[];
      try {
        if (doInicio) await _irAoInicio(e, p);
        await corpo(e);
      } finally {
        // Passo largado não colhe: o erro já seria do passo seguinte.
        if (e.vale) erros = p.colherErros();
        if (erros.isNotEmpty) e.nota('erros internos: ${erros.length} (${erros.toSet().join(', ')})');
      }
      e.conferir(erros.isEmpty, 'o app acusou erro por dentro');
    },
  );

  return [
    passo('Servidores respondem', (e) => _servidores(e, p), doInicio: false),
    passo('Início e abas', (e) => _abas(e, p)),
    passo('Abrir um título e voltar', (e) => _titulo(e, p)),
    passo('Temporadas de uma série', (e) => _temporadas(e, p)),
    passo('Busca', (e) => _busca(e, p)),
    passo('Assistir, pausar e avançar', (e) => _assistir(e, p), limite: const Duration(seconds: 150)),
    passo('Áudio e legenda', (e) => _faixas(e, p), limite: const Duration(seconds: 120)),
    passo('Vídeo baixado', (e) => _baixado(e, p)),
    passo('Girar a tela', (e) => _girar(e, p)),
    passo('Fluidez por 20 segundos', (e) => _fluidez(e, p)),
  ];
}

const _semTitulos = 'o Início não mostrou nenhum título';

Future<void> _irAoInicio(Execucao e, PilotoDoApp p) async {
  for (var vez = 0; vez < 15 && !p.noInicio; vez++) {
    p.voltar();
    await e.dormir(const Duration(seconds: 1));
  }
  e.conferir(p.noInicio, 'o app não voltou ao Início');
}

Future<void> _servidores(Execucao e, PilotoDoApp p) async {
  final servidores = await e.aguardar(p.sondarServidores());
  e.conferir(servidores.isNotEmpty, 'nenhum servidor conectado');
  final respostas = servidores.map((s) => s.tempo).nonNulls.toList()..sort();
  e.nota('${respostas.length} de ${servidores.length} ${servidores.length == 1 ? 'respondeu' : 'responderam'}');
  if (respostas.isNotEmpty) {
    final segundos = (respostas.last.inMilliseconds / 1000).toStringAsFixed(1).replaceAll('.', ',');
    e.nota('o mais lento em $segundos s');
  }
  final calados = servidores.where((s) => s.tempo == null).toList();
  if (calados.isEmpty) return;
  e.notaSoNaTela('sem resposta: ${calados.map((s) => s.nome).join(', ')}');
  e.conferir(respostas.isNotEmpty, 'nenhum servidor respondeu');
  e.conferir(calados.every((s) => s.compartilhado), 'há servidor que não respondeu');
  // O servidor de outra pessoa pode estar desligado: fica anotado, sem reprovar o app.
  final quantos = calados.length;
  e.nota(quantos == 1 ? '1 compartilhado com você não respondeu' : '$quantos compartilhados com você não responderam');
}

Future<void> _abas(Execucao e, PilotoDoApp p) async {
  await e.esperar(() => p.inicioComTitulos, _semTitulos);
  final quantas = p.abas;
  for (final aba in [for (var i = 1; i < quantas; i++) i, 0]) {
    await e.esperar(() => p.tocarAba(aba), 'a aba ${aba + 1} não aceitou o toque');
    await e.esperar(() => p.abaAberta == aba, 'a aba ${aba + 1} não abriu');
    // Tempo de a tela da aba montar: um erro dela conta neste passo.
    await e.dormir(const Duration(seconds: 1));
  }
  await e.esperar(() => p.inicioComTitulos, 'ao voltar, $_semTitulos');
  e.nota('$quantas abas');
}

Future<void> _titulo(Execucao e, PilotoDoApp p) async {
  await e.esperar(() => p.inicioComTitulos, _semTitulos);
  await e.esperar(p.tocarTituloDoInicio, 'nenhum título do Início aceitou o toque');
  await _paginaPronta(e, p);
  p.voltar();
  await e.esperar(() => p.noInicio, 'voltar não levou ao Início');
}

Future<void> _paginaPronta(Execucao e, PilotoDoApp p) =>
    e.esperar(() => p.tituloPronto, 'a página do título não ficou pronta', prazo: const Duration(seconds: 20));

Future<void> _temporadas(Execucao e, PilotoDoApp p) async {
  await e.esperar(() => p.inicioComTitulos, _semTitulos);
  final serie = await e.aguardar(p.acharSerie());
  if (serie == null) e.pular('nenhuma série com mais de uma temporada foi encontrada');
  p.abrirTitulo(serie);
  await _paginaPronta(e, p);
  await e.esperar(() => p.episodios != null, 'os episódios não apareceram');
  final antes = p.temporadaAberta;
  await e.esperar(p.tocarNomeDaTemporada, 'o nome da temporada não aceitou o toque');
  await e.esperar(p.tocarOutraTemporada, 'a lista de temporadas não abriu');
  await e.esperar(() => p.temporadaAberta != antes, 'a temporada não mudou');
  await e.esperar(() => p.episodios != null, 'os episódios da outra temporada não apareceram');
  e.nota('${p.temporadas} temporadas');
  e.nota('${p.episodios} episódios na que foi aberta');
}

Future<void> _busca(Execucao e, PilotoDoApp p) async {
  await e.esperar(() => p.inicioComTitulos, _semTitulos);
  await e.esperar(p.tocarBuscar, 'o botão Buscar não aceitou o toque');
  await e.esperar(p.escreverNaBusca, 'o campo da busca não apareceu');
  final passou = clock.stopwatch()..start();
  await e.esperar(p.tocarAchado, 'a busca não achou um título que está no Início', prazo: const Duration(seconds: 20));
  e.nota('achou em ${passou.elapsed.inSeconds} s');
  await _paginaPronta(e, p);
}

/// Abre um filme e espera o vídeo andar.
Future<void> _abrirVideo(Execucao e, PilotoDoApp p) async {
  if (p.usaPlayerDeFora) e.pular('os vídeos abrem em outro app, pela sua configuração');
  await e.esperar(() => p.inicioComTitulos, _semTitulos);
  final filme = await e.aguardar(p.acharFilme());
  if (filme == null) e.pular('nenhum filme no Início');
  p.abrirTitulo(filme);
  await _paginaPronta(e, p);
  await e.esperar(p.tocarAssistir, 'o botão Assistir não aceitou o toque');
  await _videoAndando(e, p);
}

Future<void> _videoAndando(Execucao e, PilotoDoApp p) async {
  final passou = clock.stopwatch()..start();
  Duration? pronto;
  await e.esperar(
    () {
      if (p.quadroPronto) pronto ??= passou.elapsed;
      return p.imagemNaTela;
    },
    'o vídeo não começou em 40 s',
    prazo: const Duration(seconds: 40),
  );
  final comecou = passou.elapsed;
  e.nota('começou em ${comecou.inSeconds} s');
  final coberto = comecou - (pronto ?? comecou);
  if (coberto >= const Duration(seconds: 1)) {
    e.nota('o círculo cobriu o vídeo pronto por ${coberto.inSeconds} s');
  }
  await _anda(e, p, 'a imagem apareceu, mas o vídeo não anda');
}

Future<void> _anda(Execucao e, PilotoDoApp p, String motivo) async {
  final antes = p.posicao;
  await e.esperar(() => p.posicao - antes >= const Duration(seconds: 1), motivo);
}

Future<void> _botaoDoPlayer(Execucao e, PilotoDoApp p, BotaoDoPlayer botao, String nome) async {
  // Os controles somem sozinhos: podem sumir entre conferir e tocar.
  for (var vez = 0; vez < 3; vez++) {
    if (!p.controlesAVista) {
      e.conferir(p.tocarNoVideo(), 'o vídeo não aceitou o toque');
      await e.esperar(
        () => p.controlesAVista,
        'tocar no vídeo não mostrou os controles',
        prazo: const Duration(seconds: 5),
      );
    }
    if (p.tocarNoPlayer(botao)) return;
    await e.dormir(const Duration(milliseconds: 500));
  }
  e.conferir(false, 'o botão $nome não aceitou o toque');
}

Future<void> _fecharVideo(Execucao e, PilotoDoApp p) async {
  p.voltar();
  await e.esperar(() => !p.videoAberto, 'voltar não fechou o vídeo');
}

Future<void> _assistir(Execucao e, PilotoDoApp p) async {
  await _abrirVideo(e, p);

  await _botaoDoPlayer(e, p, BotaoDoPlayer.pausar, 'de pausar');
  await e.esperar(() => p.pausado, 'o vídeo não pausou');
  final parado = p.posicao;
  await e.dormir(const Duration(seconds: 2));
  e.conferir(p.posicao - parado < const Duration(seconds: 1), 'pausado, o vídeo continuou andando');

  // Avança ainda pausado: assim o salto não se confunde com o vídeo andando.
  await _botaoDoPlayer(e, p, BotaoDoPlayer.avancar, 'de avançar');
  await e.esperar(() => p.posicao - parado >= p.avanco ~/ 2, 'o botão de avançar não avançou');

  await _botaoDoPlayer(e, p, BotaoDoPlayer.tocar, 'de tocar');
  await e.esperar(() => !p.pausado, 'o vídeo não voltou a tocar');
  await _anda(e, p, 'depois de avançar, o vídeo parou');

  await _fecharVideo(e, p);
}

Future<void> _faixas(Execucao e, PilotoDoApp p) async {
  await _abrirVideo(e, p);
  if (!p.temFaixas) e.pular('o filme escolhido não tem áudio nem legenda para trocar');
  await _botaoDoPlayer(e, p, BotaoDoPlayer.faixas, 'de áudio e legendas');
  await e.esperar(() => p.painelDeFaixas, 'o painel de áudio e legendas não abriu');
  e.nota('áudios: ${p.audios}, legendas: ${p.legendas}');
  // Só abre o painel: trocar gravaria a escolha da pessoa no servidor.
  p.voltar();
  await e.esperar(() => !p.painelDeFaixas, 'voltar não fechou o painel');
  e.conferir(p.videoAberto, 'fechar o painel fechou o vídeo');
  await _fecharVideo(e, p);
}

Future<void> _baixado(Execucao e, PilotoDoApp p) async {
  if (!p.temBaixado) e.pular('nada baixado neste aparelho');
  if (p.usaPlayerDeFora) e.pular('os vídeos abrem em outro app, pela sua configuração');
  await e.esperar(p.tocarAbaDosBaixados, 'a aba Baixados não aceitou o toque');
  await e.esperar(p.tocarBaixado, 'o vídeo baixado não aceitou o toque');
  await _videoAndando(e, p);
  e.conferir(p.tocandoDoAparelho, 'o vídeo baixado tocou pela internet');
  await _fecharVideo(e, p);
}

Future<void> _girar(Execucao e, PilotoDoApp p) async {
  if (!p.podeGirar) e.pular('tela grande não gira a pedido do app');
  await e.esperar(() => p.inicioComTitulos, _semTitulos);
  try {
    p.girar(deitada: true);
    await e.esperar(() => p.deitada, 'a tela não deitou');
    await e.dormir(const Duration(seconds: 1));
    await e.esperar(() => p.inicioComTitulos, 'com a tela deitada, $_semTitulos');
  } finally {
    p.girar(deitada: false);
  }
  await e.esperar(() => !p.deitada, 'a tela não voltou a ficar em pé');
  await e.dormir(const Duration(seconds: 1));
  await e.esperar(() => p.inicioComTitulos, 'de volta em pé, $_semTitulos');
}

Future<void> _fluidez(Execucao e, PilotoDoApp p) async {
  await e.esperar(() => p.inicioComTitulos, _semTitulos);
  p.comecarMedida();
  final passou = clock.stopwatch()..start();
  for (var paraBaixo = true; passou.elapsed < const Duration(seconds: 20); paraBaixo = !paraBaixo) {
    await e.aguardar(p.rolarInicio(paraBaixo: paraBaixo));
    await e.dormir(const Duration(milliseconds: 300));
  }
  e.conferir(p.quadrosMedidos > 0, 'o aparelho não informou os quadros');
  // Só relata: ainda não há medida de aparelhos suficientes para dizer a partir de quanto é defeito.
  e.nota(p.medida);
}
