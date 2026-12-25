import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/features/baixados/modelo.dart';

ItemBaixado item(
  EstadoDaBaixa estado, {
  String titulo = 'O nome',
  String? numero,
  bool visto = false,
  int progresso = 0,
}) => ItemBaixado(
  chave: '$titulo$numero',
  titulo: titulo,
  estado: estado,
  numero: numero,
  visto: visto,
  progresso: progresso,
);

GrupoBaixado grupo(List<ItemBaixado> itens, {bool serie = true, int bytes = 0}) =>
    GrupoBaixado(chave: 'g', titulo: 'Título', serie: serie, bytes: bytes, itens: itens);

void main() {
  const pronto = EstadoDaBaixa.pronto;

  test('nome do episódio junta o número sem repetir', () {
    expect(item(pronto, numero: '3').nome, '3. O nome');
    expect(item(pronto, numero: 'T2:E3').nome, 'T2:E3 O nome');
    expect(item(pronto, numero: '3', titulo: 'Episódio 3').nome, 'Episódio 3');
    expect(item(pronto, numero: 'T2:E3', titulo: 'Episode 3').nome, 'T2:E3');
    expect(item(pronto).nome, 'O nome');
  });

  test('Assistir abre o primeiro pronto não visto; tudo visto volta ao primeiro', () {
    final visto = item(pronto, numero: '1', visto: true);
    final proximo = item(pronto, numero: '3');
    expect(grupo([visto, item(EstadoDaBaixa.baixando), proximo]).paraAssistir, same(proximo));
    expect(grupo([visto]).paraAssistir, same(visto));
    expect(grupo([item(EstadoDaBaixa.esperando)]).paraAssistir, isNull);
  });

  test('resumo diz em uma frase o que dá para assistir', () {
    const gb = 1 << 30;
    final baixando = item(EstadoDaBaixa.baixando, progresso: 42);
    expect(grupo([item(pronto)], serie: false, bytes: 2 * gb).resumo, 'Filme, 2,0 GB');
    expect(grupo([baixando], serie: false).resumo, 'Baixando, 42%');
    expect(grupo([item(pronto)], bytes: gb).resumo, '1 episódio, 1,0 GB');
    expect(grupo([item(pronto), item(pronto)], bytes: gb).resumo, '2 episódios, 1,0 GB');
    expect(grupo([item(pronto), baixando]).resumo, '1 de 2 episódios pronto');
    expect(grupo([baixando]).resumo, 'Nenhum episódio pronto ainda');
  });

  test('estado curto na fita e completo para o leitor de tela', () {
    final pausado = item(EstadoDaBaixa.pausado, progresso: 10);
    expect(estadoEmTexto(pausado), 'Pausado');
    expect(estadoEmTexto(pausado, completo: true), 'Pausado em 10%');
    expect(estadoEmTexto(item(EstadoDaBaixa.interrompido), completo: true), 'Parou');
    expect(estadoEmTexto(item(pronto, visto: true)), 'Visto');
  });

  test('espaço do aparelho some quando o sistema não informa', () {
    expect(espacoDoAparelho(7600 << 20, 48 << 30), '7,4 GB usados, 48 GB livres');
    expect(espacoDoAparelho(512, null), '512 B usados');
  });
}
