import '../../media/media_item.dart';

/// Os botões do player que o teste completo usa.
enum BotaoDoPlayer { pausar, tocar, avancar, faixas }

/// Um servidor da conta, na sonda do teste. [nome] só pode aparecer na tela, nunca no relatório copiado.
class ServidorSondado {
  const ServidorSondado({required this.nome, this.tempo, this.compartilhado = false});

  final String nome;

  /// Quanto levou para responder; `null` se não respondeu.
  final Duration? tempo;

  /// Plex de outra pessoa. Quando está desligado, nem o app nem quem testa tem o que consertar.
  final bool compartilhado;
}

/// O que o teste completo enxerga e faz no app do celular.
///
/// Todo `tocar…` devolve `false`, sem tocar, enquanto o botão não existe, está coberto ou fora da tela: quem chama
/// tenta de novo até o prazo. Nada aqui espera; quem espera é o passo, que sabe parar quando a pessoa interrompe.
abstract interface class PilotoDoApp {
  /// Antes do primeiro passo: nada do que o teste tocar conta como assistido.
  void preparar();

  /// Fecha o que o teste abriu e devolve o app como estava.
  Future<void> encerrar();

  /// Os tipos dos erros que o app acusou por dentro desde a última vez que alguém perguntou.
  List<String> colherErros();

  /// Pergunta a cada servidor da conta se ele está no ar, também aos que o app não conseguiu ligar.
  Future<List<ServidorSondado>> sondarServidores();

  // --- Início e abas -------------------------------------------------------

  /// A primeira aba está aberta e não há nada por cima dela.
  bool get noInicio;

  /// Um passo para trás, como o gesto de voltar. Nunca sai do app.
  void voltar();

  int get abas;
  int get abaAberta;
  bool tocarAba(int qual);

  bool get inicioComTitulos;
  bool tocarTituloDoInicio();

  // --- página do título ----------------------------------------------------

  /// Um filme, entre os títulos que o Início mostra; `null` se não houver.
  Future<MediaItem?> acharFilme();

  /// Uma série com mais de uma temporada: primeiro no Início, depois nas bibliotecas; `null` se não houver.
  Future<MediaItem?> acharSerie();
  void abrirTitulo(MediaItem titulo);

  /// A página do título está aberta e o botão principal já pode ser usado.
  bool get tituloPronto;

  int get temporadas;
  String? get temporadaAberta;

  /// Quantos episódios a temporada aberta mostra; `null` enquanto carregam.
  int? get episodios;
  bool tocarNomeDaTemporada();
  bool tocarOutraTemporada();

  // --- busca ---------------------------------------------------------------

  bool tocarBuscar();

  /// Escreve na busca o nome de um título que está no Início.
  bool escreverNaBusca();

  /// Toca nesse título entre os resultados.
  bool tocarAchado();

  // --- player --------------------------------------------------------------

  bool get usaPlayerDeFora;
  bool tocarAssistir();
  bool get videoAberto;

  /// O decodificador já tem a primeira imagem, mesmo que o círculo de carregando ainda a cubra.
  bool get quadroPronto;

  /// A pessoa vê o vídeo: a imagem existe e o círculo de carregando saiu da frente.
  bool get imagemNaTela;
  bool get pausado;
  Duration get posicao;

  /// Quanto o botão de avançar pula.
  Duration get avanco;
  bool get controlesAVista;
  bool tocarNoVideo();
  bool tocarNoPlayer(BotaoDoPlayer botao);

  /// O vídeo tem faixas para escolher, então o botão de áudio e legendas aparece.
  bool get temFaixas;
  bool get painelDeFaixas;
  int get audios;
  int get legendas;

  // --- baixados ------------------------------------------------------------

  bool get temBaixado;
  bool tocarAbaDosBaixados();
  bool tocarBaixado();
  bool get tocandoDoAparelho;

  // --- tela ----------------------------------------------------------------

  /// Em tela grande o Android ignora o pedido de girar.
  bool get podeGirar;
  bool get deitada;
  void girar({required bool deitada});

  void comecarMedida();
  Future<void> rolarInicio({required bool paraBaixo});
  int get quadrosMedidos;
  String get medida;
}
