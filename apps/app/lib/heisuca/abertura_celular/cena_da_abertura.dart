import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

import '../heisuca_logo.dart';
import '../heisuca_theme.dart';
import '../theme/heisuca_base.dart';
import 'arte.dart';
import 'marca_kanji.dart';

/// Um desenho parado que já virou imagem, e o lugar dele na cena.
typedef _Foto = ({ui.Image imagem, Rect onde});

const _abre = Cubic(.2, .8, .2, 1);
const _corre = Cubic(.45, .05, .2, 1);
const _balanca = Cubic(.42, 0, .58, 1);

/// Quando cada parte do nome entra, em segundos.
typedef _TemposDoNome = ({double kanji, double passo, double duracao, double selo, double marca, double sub});

/// A abertura do celular quadro a quadro: a porta corre, a câmera atravessa duas salas e para no jardim.
/// Tudo é medido em `u`, a unidade que faz a mesma cena caber em qualquer tela.
class CenaDaAbertura {
  CenaDaAbertura(this.tela, double pontosPorPixel, {required this.curta})
    : _u = math.min(tela.height / 1080, tela.width / 620) {
    // Acima de 1080 pontos de largura a diferença não se vê e a memória dobra.
    _nitidez = _u * math.min(pontosPorPixel, 1080 / math.min(tela.width, tela.height));
    final fimDoTexto = (_h - 1080) / 2 + 822;
    _agua = fimDoTexto + math.max(34, (_h - fimDoTexto) * .16);
    _preparos = [
      () => (_porta, _sombraDaPorta),
      () => _jardim,
      if (!curta) ...[() => (_marrom, _folhasPintadas), () => (_violeta, _folhaDePapel)],
      () => (_marca, _sub, _kanji),
    ];
  }

  static const corDeFundo = Color(0xFF0F0D13);
  static const _corDoTexto = Color(0xFFF5F4F8);

  final Size tela;
  final bool curta;
  final double _u;
  late final double _w = tela.width / _u, _h = tela.height / _u;
  late final double _nitidez, _agua;
  late final List<Object Function()> _preparos;
  final _descartar = <void Function()>[];

  /// Duração em segundos, do começo até o nome inteiro na tela.
  double get total => curta ? 1.65 : 6.8;

  /// Prepara um desenho pesado por quadro, enquanto a porta ainda está fechada.
  void adiantar() {
    if (_preparos.isNotEmpty) _preparos.removeAt(0)();
  }

  void dispose() {
    for (final d in _descartar) {
      d();
    }
    _descartar.clear();
  }

  /// Desenha o instante [t] da história. [lacos] move flores e vaga-lumes, que seguem vivos no fim.
  void pintar(Canvas c, double t, double lacos) {
    c
      ..save()
      ..clipRect(Offset.zero & tela)
      ..drawRect(Offset.zero & tela, Paint()..color = corDeFundo)
      ..scale(_u);
    final inicioDaPorta = curta ? .2 : .75;
    if (t > (curta ? .1 : 2.35)) _pintarJardim(c, t, lacos);
    if (!curta && t > 1.45) _pintarSala(c, t, _violeta, z: 1.9, b: 1.14, abre: 2.35, folha: (_) => _folhaDePapel);
    if (!curta && t > inicioDaPorta) {
      _pintarSala(c, t, _marrom, z: 1, b: 1, abre: 1.45, folha: (i) => _folhasPintadas[i]);
    }
    _pintarNome(c, t);
    _pintarPorta(c, _andou(t, inicioDaPorta, curta ? .95 : 1.25, _corre), lacos);
    c.restore();
  }

  // Tempo

  static double _andou(double t, double inicio, double duracao, Curve curva) =>
      curva.transform(((t - inicio) / duracao).clamp(0.0, 1.0));

  /// Vai e volta sem parar, de 0 a 1.
  static double _vaivem(double t, double duracao) {
    final x = t / duracao, resto = x - x.floor();
    return _balanca.transform(x.floor().isOdd ? 1 - resto : resto);
  }

  static double _entre(double a, double b, double p) => a + (b - a) * p;

  /// Quanto da caminhada da câmera já passou, de 0 a 1.
  static double _caminhada(double t) => ((t - 1.75) / 3.35).clamp(0.0, 1.0);
  static double _avanco(double p) => 1 - math.cos(math.pi * p);

  // Jardim

  late final _jardim = _fotografarJardim();
  late final Offset _fuga = Offset(_w / 2, _h * alturaDaFuga);

  ({_Foto fundo, List<_Foto> flores}) _fotografarJardim() {
    // A câmera começa longe e vê além da tela; na versão curta, quase nada.
    final lado = curta ? .1 : .22, topo = curta ? .06 : .24, sobra = curta ? .05 : .22;
    late Sorteio sorteio;
    final fundo = _fotografar(
      Rect.fromLTRB(-sobra * _w, -sobra * _h, (1 + sobra) * _w, (1 + sobra) * _h),
      (c) => sorteio = pintarJardim(c, _w, _h, lua: Offset(_w / 2, (_h - 1080) / 2 + 412), raio: 232, agua: _agua),
    );
    return (
      fundo: fundo,
      flores: [
        for (final p in floresDoJardim(sorteio, _w, _h))
          _fotografar(Rect.fromLTRB(-lado * _w, -topo * _h, (1 + lado) * _w, p.fundo + 4), p.pintar),
      ],
    );
  }

  void _pintarJardim(Canvas c, double t, double lacos) {
    final escala = curta ? _entre(.93, 1, _andou(t, .1, 1.5, _abre)) : 5 / (7 - _avanco(_caminhada(t)));
    c.save();
    _aumentar(c, escala, _fuga);
    _colar(c, _jardim.fundo);
    for (final (i, flor) in _jardim.flores.indexed) {
      final angulo = (.5 + i * .15) * (2 * _vaivem(lacos + 1.3 * i, 4.2 + .9 * i) - 1);
      c.save();
      _girar(c, angulo, Offset(_w / 2, 0));
      _colar(c, flor);
      c.restore();
    }
    _pintarVagaLumes(c, lacos);
    c.restore();
  }

  late final _vagaLumes = _sortearVagaLumes();

  static List<({Offset onde, Offset voo, double duracao, double atraso})> _sortearVagaLumes() {
    final r = Sorteio(9);
    return [
      for (var i = 0; i < 9; i++)
        (
          onde: Offset(.08 + r() * .84, .6 + r() * .33),
          voo: Offset((r() - .5) * 90, -20 - r() * 60),
          duracao: 5 + r() * 4,
          atraso: r() * 3,
        ),
    ];
  }

  void _pintarVagaLumes(Canvas c, double lacos) {
    final ponto = 2.5 / _u;
    for (final v in _vagaLumes) {
      if (lacos < v.atraso) continue;
      final x = (lacos - v.atraso) / v.duracao, p = _balanca.transform(x - x.floor());
      final (luz, ir, subir) = switch (p) {
        < .4 => (.9 * p / .4, .5 * p / .4, .6 * p / .4),
        < .7 => (_entre(.9, .15, (p - .4) / .3), _entre(.5, .8, (p - .4) / .3), _entre(.6, .8, (p - .4) / .3)),
        _ => (_entre(.15, 0, (p - .7) / .3), _entre(.8, 1, (p - .7) / .3), _entre(.8, 1, (p - .7) / .3)),
      };
      final centro = Offset(v.onde.dx * _w + v.voo.dx * ir / _u, v.onde.dy * _h + v.voo.dy * subir / _u);
      c
        ..drawCircle(
          centro,
          ponto * 4.4,
          Paint()
            ..shader = ui.Gradient.radial(
              centro,
              ponto * 4.4,
              [
                for (final a in const [.5, .3, .08, 0.0]) const Color(0xFFB8ADDE).withValues(alpha: a * luz),
              ],
              const [0, .5, .8, 1],
            ),
        )
        ..drawCircle(centro, ponto, Paint()..color = const Color(0xFFE9E2FF).withValues(alpha: luz));
    }
  }

  // Salas

  late final ui.Picture _marrom = _gravar((c) => pintarSala(c, _w, _h, salaMarrom));
  late final ui.Picture _violeta = _gravar((c) => pintarSala(c, _w, _h, salaVioleta));
  late final Size _folha = Size(vaoDaSala.width / 2 * _w, vaoDaSala.height * _h);
  late final List<ui.Picture> _folhasPintadas = [
    for (final lado in const [-1, 1]) _gravar((c) => pintarFolhaPintada(c, _folha.width, _folha.height, lado)),
  ];
  late final ui.Picture _folhaDePapel = _gravar((c) => pintarFolhaDePapel(c, _folha.width, _folha.height));

  void _pintarSala(
    Canvas c,
    double t,
    ui.Picture comodo, {
    required double z,
    required double b,
    required double abre,
    required ui.Picture Function(int) folha,
  }) {
    // 60 quadros-chave, como na prova: a sala some entre dois deles, e não de uma vez.
    double escala(double p) => _avanco(p) < z ? b / (z - _avanco(p)) : 9;
    final p = _caminhada(t) * 60, antes = p.floor(), resto = p - antes;
    double noQuadro(double Function(double) valor) =>
        _entre(valor(antes / 60), valor(math.min(antes + 1, 60) / 60), resto);
    final visivel = noQuadro((p) => escala(p) < 1.75 ? 1 : 0);
    if (visivel <= 0) return;
    if (visivel < 1) {
      c.saveLayer(Offset.zero & Size(_w, _h), Paint()..color = Color.fromRGBO(0, 0, 0, visivel));
    } else {
      c.save();
    }
    _aumentar(c, noQuadro((p) => math.min(escala(p), 2.3)), _fuga);
    final aberta = _andou(t, abre, .95, _corre) * .97 * _folha.width;
    if (aberta < .97 * _folha.width) {
      for (final (i, lado) in const [-1, 1].indexed) {
        c
          ..save()
          ..translate(vaoDaSala.left * _w + i * _folha.width + lado * aberta, vaoDaSala.top * _h)
          ..drawPicture(folha(i))
          ..restore();
      }
    }
    c
      ..drawPicture(comodo)
      ..restore();
  }

  // Porta

  late final _porta = _montarPorta();
  late final _Foto _sombraDaPorta = _fotografar(
    Rect.fromLTRB(-.06 * _w, -.02 * _h, 1.06 * _w, _h),
    portaDeEntrada(_w, _h).sombra,
    nitidez: .33,
    desfoque: 5,
  );

  ({ui.Picture papel, ui.Picture madeira}) _montarPorta() {
    final p = portaDeEntrada(_w, _h);
    return (papel: _gravar(p.papel), madeira: _gravar(p.madeira));
  }

  void _pintarPorta(Canvas c, double aberta, double lacos) {
    if (aberta >= 1) return;
    final folha = Offset.zero & Size(_w, _h), alcance = 90 / _u;
    c
      ..save()
      ..translate(-1.02 * _w * aberta, 0);
    final beira = Rect.fromLTWH(_w, 0, alcance, _h);
    if (aberta > 0) {
      c.drawRect(
        beira,
        Paint()
          ..shader = ui.Gradient.linear(
            beira.topLeft,
            beira.topRight,
            [
              for (final a in const [.5, .309, .159, .067, .023, 0.0]) Color.fromRGBO(0, 0, 0, a),
            ],
            const [0, 1 / 6, 2 / 6, 3 / 6, 4 / 6, 1],
          ),
      );
    }
    c
      ..drawPicture(_porta.papel)
      ..save()
      ..clipRect(folha);
    _girar(c, 1.1 * (2 * _vaivem(lacos, 2.6) - 1), Offset(_w / 2, 0));
    _colar(c, _sombraDaPorta);
    c
      ..restore()
      ..drawPicture(_porta.madeira)
      ..restore();
  }

  // Nome

  _TemposDoNome get _tempos => curta
      ? (kanji: .55, passo: 0, duracao: .5, selo: .85, marca: .8, sub: .95)
      : (kanji: 4.25, passo: .17, duracao: .8, selo: 5.35, marca: 5.6, sub: 6.1);

  late final List<Path> _kanji = [for (final traco in kanjiDaMarca) lerTraco(traco)];
  late final Path _kanjiNoSelo = lerTraco(kanjiDoSelo);

  late final TextPainter _marca = _escrever(
    'HEISUCA',
    const TextStyle(
      fontFamily: HeisucaBase.fonteLogotipo,
      fontWeight: FontWeight.w300,
      fontVariations: [FontVariation.weight(300)],
      fontSize: 46,
      height: 1,
      letterSpacing: .62 * 46,
      color: _corDoTexto,
      shadows: [Shadow(color: Color(0xAA0F0D13), blurRadius: 14.7)],
    ),
  );
  late final TextPainter _sub = _escrever(
    heisucaSlogan,
    TextStyle(
      fontFamily: HeisucaTheme.fonteTexto,
      fontSize: math.max(28, 13 / _u),
      height: 1.2,
      color: const Color(0xFFD8D3E6),
      shadows: const [Shadow(color: corDeFundo, blurRadius: 11.3)],
    ),
  );

  TextPainter _escrever(String texto, TextStyle estilo) {
    final p = TextPainter(
      text: TextSpan(
        text: texto,
        style: estilo.copyWith(leadingDistribution: TextLeadingDistribution.even),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    _descartar.add(p.dispose);
    return p;
  }

  void _pintarNome(Canvas c, double t) {
    final tempos = _tempos;
    c
      ..save()
      ..translate(_w / 2, _h / 2);
    for (final (i, traco) in _kanji.indexed) {
      final p = _andou(t, tempos.kanji + i * tempos.passo, tempos.duracao, _abre);
      if (p == 0) continue;
      c
        ..save()
        ..translate(-66, -334 + i * 140 + .09 * 132 * (1 - p))
        ..scale(.132)
        ..translate(0, 880)
        ..drawPath(traco, Paint()..color = _corDoTexto.withValues(alpha: p))
        ..restore();
    }
    final selo = _andou(t, tempos.selo, .45, _abre);
    if (selo > 0) {
      c
        ..save()
        ..translate(92 + 31, 16 + 31)
        ..scale(_entre(1.5, 1, selo) * 62 / 1024)
        ..translate(-512, -512)
        ..drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 1024, 1024), const Radius.circular(102.4)),
          Paint()..color = const Color(0xFFC84127).withValues(alpha: selo),
        )
        ..translate(71.68, 846.64)
        ..scale(.88064)
        ..drawPath(_kanjiNoSelo, Paint()..color = const Color(0xFFFFF8F0).withValues(alpha: selo))
        ..restore();
    }
    _pintarTexto(c, _marca, -_marca.width / 2, 160, _andou(t, tempos.marca, .7, Curves.easeOut));
    _pintarTexto(c, _sub, -_sub.width / 2, 247, _andou(t, tempos.sub, .7, Curves.easeOut));
    c.restore();
  }

  void _pintarTexto(Canvas c, TextPainter texto, double x, double y, double visivel) {
    if (visivel == 0) return;
    if (visivel < 1) {
      final area = (Offset(x, y) & texto.size).inflate(40);
      c.saveLayer(area, Paint()..color = Color.fromRGBO(0, 0, 0, visivel));
    }
    texto.paint(c, Offset(x, y));
    if (visivel < 1) c.restore();
  }

  // Ferramentas

  static void _aumentar(Canvas c, double escala, Offset origem) => c
    ..translate(origem.dx, origem.dy)
    ..scale(escala)
    ..translate(-origem.dx, -origem.dy);

  static void _girar(Canvas c, double graus, Offset origem) => c
    ..translate(origem.dx, origem.dy)
    ..rotate(graus * math.pi / 180)
    ..translate(-origem.dx, -origem.dy);

  ui.Picture _gravar(void Function(Canvas) pintar) {
    final gravador = ui.PictureRecorder();
    pintar(Canvas(gravador));
    final desenho = gravador.endRecording();
    _descartar.add(desenho.dispose);
    return desenho;
  }

  /// Desenho pesado que não muda: pinta uma vez e guarda como imagem.
  _Foto _fotografar(Rect onde, void Function(Canvas) pintar, {double nitidez = 1, double desfoque = 0}) {
    final k = math.min(_nitidez * nitidez, 4000 / onde.longestSide);
    final gravador = ui.PictureRecorder();
    final c = Canvas(gravador)
      ..scale(k)
      ..translate(-onde.left, -onde.top);
    if (desfoque > 0) {
      c.saveLayer(null, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: desfoque, sigmaY: desfoque));
    }
    pintar(c);
    if (desfoque > 0) c.restore();
    final desenho = gravador.endRecording();
    final largura = (onde.width * k).ceil(), altura = (onde.height * k).ceil();
    final imagem = desenho.toImageSync(largura, altura);
    desenho.dispose();
    _descartar.add(imagem.dispose);
    return (imagem: imagem, onde: onde.topLeft & Size(largura / k, altura / k));
  }

  static void _colar(Canvas c, _Foto f) => c.drawImageRect(
    f.imagem,
    Offset.zero & Size(f.imagem.width.toDouble(), f.imagem.height.toDouble()),
    f.onde,
    Paint()..filterQuality = FilterQuality.low,
  );
}
