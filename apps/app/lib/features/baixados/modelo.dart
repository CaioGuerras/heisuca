import 'package:flutter/widgets.dart';

import '../inicio/modelo.dart';

/// Dados prontos para a tela, sem dependência de rede ou armazenamento.
class ItemBaixado {
  const ItemBaixado({
    required this.chave,
    required this.titulo,
    required this.estado,
    this.numero,
    this.visto = false,
    this.arte,
    this.progresso = 0,
    this.aoPausar,
    this.aoRetomar,
    this.aoAssistir,
    this.aoApagar,
  });
  final String chave;
  final String titulo;
  final EstadoDaBaixa estado;

  /// Posição na série: "3" ou, com mais de uma temporada baixada, "T2:E3".
  final String? numero;
  final bool visto;
  final FazArte? arte;
  final int progresso;
  final VoidCallback? aoPausar;
  final VoidCallback? aoRetomar;
  final VoidCallback? aoAssistir;
  final VoidCallback? aoApagar;

  bool get pronto => estado == EstadoDaBaixa.pronto;

  /// "3. O nome do episódio"; o servidor que só repete o número ("Episódio 3") não aparece duas vezes.
  String get nome {
    final n = numero;
    if (n == null) return titulo;
    final soNumero = RegExp(r'^(epis[oó]dio|episode|ep\.?)\s*\d+$', caseSensitive: false).hasMatch(titulo.trim());
    final comTemporada = n.startsWith('T');
    if (soNumero) return comTemporada ? n : titulo;
    return comTemporada ? '$n $titulo' : '$n. $titulo';
  }
}

enum EstadoDaBaixa { esperando, baixando, pausado, interrompido, pronto }

class GrupoBaixado {
  const GrupoBaixado({
    required this.chave,
    required this.titulo,
    required this.serie,
    required this.bytes,
    required this.itens,
    this.arte,
    this.hash,
    this.manter,
    this.aoApagarVistos,
    this.aoManter,
  });
  final String chave;
  final String titulo;
  final bool serie;
  final int bytes;
  final List<ItemBaixado> itens;

  /// Imagem larga (16:9) do título.
  final FazArte? arte;
  final String? hash;
  final int? manter;
  final VoidCallback? aoApagarVistos;
  final ValueChanged<int?>? aoManter;

  /// O que "Assistir" abre: o primeiro pronto ainda não visto ou, com tudo visto, o primeiro pronto.
  ItemBaixado? get paraAssistir {
    final prontos = itens.where((i) => i.pronto);
    return prontos.where((i) => !i.visto).firstOrNull ?? prontos.firstOrNull;
  }

  /// Uma frase: quanto já dá para assistir e quanto ocupa.
  String get resumo {
    final espaco = bytes > 0 ? ', ${espacoEmTexto(bytes)}' : '';
    if (!serie) {
      final item = itens.first;
      return item.pronto ? 'Filme$espaco' : estadoEmTexto(item, completo: true);
    }
    final total = itens.length;
    final prontos = itens.where((i) => i.pronto).length;
    final episodios = total == 1 ? 'episódio' : 'episódios';
    if (prontos == total) return '$total $episodios$espaco';
    if (prontos == 0) return 'Nenhum episódio pronto ainda';
    return '$prontos de $total episódios ${prontos == 1 ? 'pronto' : 'prontos'}';
  }
}

/// Estado em uma ou duas palavras; [completo] junta o quanto já baixou.
String estadoEmTexto(ItemBaixado item, {bool completo = false}) {
  final quanto = '${item.progresso.clamp(0, 100)}%';
  return switch (item.estado) {
    EstadoDaBaixa.pronto => item.visto ? 'Visto' : 'Pronto',
    EstadoDaBaixa.baixando => completo ? 'Baixando, $quanto' : quanto,
    EstadoDaBaixa.esperando => 'Na fila',
    EstadoDaBaixa.pausado => completo && item.progresso > 0 ? 'Pausado em $quanto' : 'Pausado',
    EstadoDaBaixa.interrompido => completo && item.progresso > 0 ? 'Parou em $quanto' : 'Parou',
  };
}

String espacoEmTexto(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1).replaceAll('.', ',')} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB';
  final gb = bytes / (1024 * 1024 * 1024);
  return '${gb.toStringAsFixed(gb < 10 ? 1 : 0).replaceAll('.', ',')} GB';
}

/// "7,1 GB usados, 48 GB livres"; sem o espaço livre, só o que está em uso.
String espacoDoAparelho(int usados, int? livres) => livres == null
    ? '${espacoEmTexto(usados)} usados'
    : '${espacoEmTexto(usados)} usados, ${espacoEmTexto(livres)} livres';
