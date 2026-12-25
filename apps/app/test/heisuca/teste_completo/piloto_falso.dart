import 'package:clock/clock.dart';
import 'package:heisuca/heisuca/teste_completo/piloto.dart';
import 'package:heisuca/media/media_item.dart';

import '../../test_helpers/media_items.dart';

enum _Tela { titulo, busca, video, faixas, temporadas }

/// Um app de mentira em que tudo dá certo. Cada teste estraga uma coisa.
class PilotoFalso implements PilotoDoApp {
  final feitos = <String>[];
  final _pilha = <_Tela>[];
  int _aba = 0;

  /// Toques que o app ignora, pelo nome.
  final surdos = <String>{};

  bool _toque(String nome) {
    if (surdos.contains(nome)) return false;
    feitos.add(nome);
    return true;
  }

  bool _em(_Tela tela) => _pilha.isNotEmpty && _pilha.last == tela;

  @override
  void preparar() => feitos.add('preparar');
  @override
  Future<void> encerrar() async => feitos.add('encerrar');

  var erros = <String>[];
  @override
  List<String> colherErros() {
    final colhidos = erros;
    erros = [];
    return colhidos;
  }

  List<ServidorSondado> servidores = const [
    ServidorSondado(nome: 'Acervo', tempo: Duration(milliseconds: 300)),
    ServidorSondado(nome: 'Cinemateca', tempo: Duration(milliseconds: 810), compartilhado: true),
  ];
  @override
  Future<List<ServidorSondado>> sondarServidores() async => servidores;

  bool voltarFunciona = true;
  @override
  bool get noInicio => _pilha.isEmpty && _aba == 0;
  @override
  void voltar() {
    feitos.add('voltar');
    if (!voltarFunciona) return;
    if (_pilha.isNotEmpty) {
      _pilha.removeLast();
    } else {
      _aba = 0;
    }
  }

  @override
  int abas = 4;
  @override
  int get abaAberta => _aba;
  @override
  bool tocarAba(int qual) {
    if (!_toque('aba $qual')) return false;
    _aba = qual;
    return true;
  }

  @override
  bool inicioComTitulos = true;
  @override
  bool tocarTituloDoInicio() => _abrir(_Tela.titulo, 'cartão');

  bool _abrir(_Tela tela, String nome) {
    if (!_toque(nome)) return false;
    _pilha.add(tela);
    return true;
  }

  MediaItem? filme = testMediaItem(id: 'filme');
  MediaItem? serie = testMediaItem(id: 'serie');
  @override
  Future<MediaItem?> acharFilme() async => filme;
  @override
  Future<MediaItem?> acharSerie() async => serie;
  @override
  void abrirTitulo(MediaItem titulo) => _abrir(_Tela.titulo, 'abrir ${titulo.id}');

  bool tituloCarrega = true;
  @override
  bool get tituloPronto => tituloCarrega && _em(_Tela.titulo);

  bool temporadaMuda = true;
  @override
  int temporadas = 3;
  @override
  String? temporadaAberta = 'Temporada 1';
  @override
  int? episodios = 12;
  @override
  bool tocarNomeDaTemporada() => _abrir(_Tela.temporadas, 'nome da temporada');
  @override
  bool tocarOutraTemporada() {
    if (!_em(_Tela.temporadas) || !_toque('outra temporada')) return false;
    _pilha.removeLast();
    if (temporadaMuda) temporadaAberta = 'Temporada 2';
    return true;
  }

  bool buscaAcha = true;
  bool _escreveu = false;
  @override
  bool tocarBuscar() => _abrir(_Tela.busca, 'buscar');
  @override
  bool escreverNaBusca() => _escreveu = _em(_Tela.busca);
  @override
  bool tocarAchado() => buscaAcha && _escreveu && _abrir(_Tela.titulo, 'achado');

  @override
  bool usaPlayerDeFora = false;
  bool imagemVem = true;

  /// Quanto o círculo de carregando fica na frente da imagem pronta.
  Duration circulo = Duration.zero;
  bool videoAnda = true;
  bool pausaDeVerdade = true;
  bool avancaDeVerdade = true;
  var _desde = Duration.zero;
  var _relogio = clock.stopwatch();
  bool _pausado = false;
  bool _controles = false;
  bool _doAparelho = false;

  void _comecarVideo({required bool doAparelho}) {
    _doAparelho = doAparelho;
    _desde = Duration.zero;
    _relogio = clock.stopwatch()..start();
    _pausado = false;
    _controles = false;
  }

  @override
  bool tocarAssistir() {
    if (!_em(_Tela.titulo) || !_abrir(_Tela.video, 'assistir')) return false;
    _comecarVideo(doAparelho: false);
    return true;
  }

  @override
  bool get videoAberto => _pilha.contains(_Tela.video);
  @override
  bool get quadroPronto => videoAberto && imagemVem;
  @override
  bool get imagemNaTela => quadroPronto && _relogio.elapsed >= circulo;
  @override
  bool get pausado => _pausado;
  @override
  Duration get posicao => _desde + (videoAnda ? _relogio.elapsed : Duration.zero);
  @override
  Duration avanco = const Duration(seconds: 10);
  @override
  bool get controlesAVista => _controles;
  @override
  bool tocarNoVideo() {
    if (!_toque('vídeo')) return false;
    _controles = !_controles;
    return true;
  }

  @override
  bool tocarNoPlayer(BotaoDoPlayer botao) {
    if (!_controles || !_toque(botao.name)) return false;
    switch (botao) {
      case BotaoDoPlayer.pausar:
        _pausado = true;
        if (pausaDeVerdade) _relogio.stop();
      case BotaoDoPlayer.tocar:
        _pausado = false;
        _relogio.start();
      case BotaoDoPlayer.avancar:
        if (avancaDeVerdade) _desde += avanco;
      case BotaoDoPlayer.faixas:
        _pilha.add(_Tela.faixas);
    }
    // Some logo depois do toque, para o passo ter de chamar os controles de novo.
    _controles = false;
    return true;
  }

  @override
  bool temFaixas = true;
  @override
  bool get painelDeFaixas => _em(_Tela.faixas);
  @override
  int audios = 2;
  @override
  int legendas = 5;

  bool baixadoVemDoAparelho = true;
  @override
  bool temBaixado = true;
  @override
  bool tocarAbaDosBaixados() => tocarAba(3);
  @override
  bool tocarBaixado() {
    if (_aba != 3 || !_abrir(_Tela.video, 'baixado')) return false;
    _comecarVideo(doAparelho: baixadoVemDoAparelho);
    return true;
  }

  @override
  bool get tocandoDoAparelho => _doAparelho;

  @override
  bool podeGirar = true;
  bool giraDeVerdade = true;
  bool _deitada = false;
  @override
  bool get deitada => _deitada;
  @override
  void girar({required bool deitada}) {
    feitos.add(deitada ? 'deitar' : 'levantar');
    if (giraDeVerdade) _deitada = deitada;
  }

  @override
  void comecarMedida() => feitos.add('medir');
  @override
  Future<void> rolarInicio({required bool paraBaixo}) async {
    feitos.add(paraBaixo ? 'descer' : 'subir');
    await Future<void>.delayed(const Duration(milliseconds: 700));
  }

  @override
  int quadrosMedidos = 1200;
  @override
  String medida = '1200 quadros, 3 travadas';
}
