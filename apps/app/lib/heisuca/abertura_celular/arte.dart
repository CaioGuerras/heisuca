import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

// Desenhos da abertura, em unidades da cena: `largura` e `altura` da tela já divididas por `u`.
// Os números vêm da prova aprovada; a ordem dos sorteios faz parte do desenho e não pode mudar.

/// Sorteio com semente: o mesmo desenho sai igual em todo aparelho.
class Sorteio {
  Sorteio(int semente) : _s = semente.toSigned(32);
  int _s;

  double call() {
    _s = (_s + 0x6d2b79f5).toSigned(32);
    var t = _vezes(_s ^ (_s.toUnsigned(32) >> 15), 1 | _s);
    t = (t + _vezes(t ^ (t.toUnsigned(32) >> 7), 61 | t)).toSigned(32) ^ t;
    return (t ^ (t.toUnsigned(32) >> 14)).toUnsigned(32) / 4294967296;
  }

  // Multiplicação de 32 bits em duas metades: na web o inteiro do Dart só guarda 53 bits.
  static int _vezes(int a, int b) {
    final alto = (a.toUnsigned(32) >> 16) * b.toUnsigned(32), baixo = (a & 0xffff) * b.toUnsigned(32);
    return (((alto & 0xffff) * 0x10000) + baixo).toSigned(32);
  }
}

typedef _Parada = (double, int, double);

Color _cor(int rgb, [double opacidade = 1]) => Color(0xFF000000 | rgb).withValues(alpha: opacidade);
Paint _tinta(int rgb, [double opacidade = 1]) => Paint()..color = _cor(rgb, opacidade);
Paint _traco(int rgb, double largura, [double opacidade = 1]) => Paint()
  ..color = _cor(rgb, opacidade)
  ..style = PaintingStyle.stroke
  ..strokeWidth = largura;

Paint _deCimaABaixo(Rect r, List<_Parada> p) => Paint()
  ..shader = Gradient.linear(
    r.topCenter,
    r.bottomCenter,
    [for (final (_, c, a) in p) _cor(c, a)],
    [for (final (o, _, _) in p) o],
  );

/// Degradê redondo dentro da caixa do desenho; numa caixa achatada ele vira elipse.
Paint _doCentro(Rect r, List<_Parada> p, {double cy = .5, double raio = .5}) {
  final matriz = Float64List(16)
    ..[0] = r.width
    ..[5] = r.height
    ..[10] = 1
    ..[12] = r.left
    ..[13] = r.top
    ..[15] = 1;
  return Paint()
    ..shader = Gradient.radial(
      Offset(.5, cy),
      raio,
      [for (final (_, c, a) in p) _cor(c, a)],
      [for (final (o, _, _) in p) o],
      TileMode.clamp,
      matriz,
    );
}

Paint _emVolta(Offset centro, double raio, List<_Parada> p) =>
    Paint()
      ..shader = Gradient.radial(centro, raio, [for (final (_, c, a) in p) _cor(c, a)], [for (final (o, _, _) in p) o]);

void _petala(Path d, double x, double y, double r, [double k = .74]) =>
    d.addOval(Rect.fromCenter(center: Offset(x, y), width: 2 * r, height: 2 * r * k));
void _poligono(Path d, List<Offset> p) => d.addPolygon(p, true);
void _linha(Path d, Offset a, Offset b) => d
  ..moveTo(a.dx, a.dy)
  ..lineTo(b.dx, b.dy);
void _caixa(Path d, double x, double y, double w, double h) => d.addRect(Rect.fromLTWH(x, y, w, h));

typedef Cacho = ({double x, double y, double comprimento, double largura});

/// Cachos de glicínia somados em quatro tons, do fundo para a frente.
({List<Path> tons, Path hastes}) _cachos(Sorteio rnd, List<Cacho> lista) {
  final tons = [Path(), Path(), Path(), Path()], hastes = Path();
  for (final c in lista) {
    final curva = (rnd() - .5) * c.largura * .9;
    final passos = (c.comprimento / 5.2).round();
    hastes
      ..moveTo(c.x, c.y - 30)
      ..quadraticBezierTo(c.x, c.y + c.comprimento * .5, c.x + curva, c.y + c.comprimento * .96);
    for (var i = 0; i < passos; i++) {
      final t = i / passos;
      final meia = c.largura * .5 * math.pow(1 - t, .75) * math.min(1, .45 + t * 5);
      final r = 7.6 - 5 * t, cx = c.x + curva * t * t, cy = c.y + c.comprimento * t;
      for (var j = 0; j < (t > .82 ? 1 : 3); j++) {
        final lado = (rnd() * 2 - 1) * meia;
        final claro = rnd() + (1 - lado.abs() / (meia + 1)) * .35 - t * .55;
        final tom = claro > .86
            ? 3
            : claro > .5
            ? 2
            : claro > .15
            ? 1
            : 0;
        final desce = rnd() * 7;
        _petala(tons[tom], cx + lado, cy + desce, r * (.75 + rnd() * .45));
      }
    }
  }
  return (tons: tons, hastes: hastes);
}

void _folhagem(Canvas tela, Sorteio rnd, double x0, double x1, double y, double alt, int q, int cor) {
  final d = Path();
  for (var i = 0; i < q; i++) {
    final x = x0 + rnd() * (x1 - x0), yy = y + rnd() * alt, a = rnd() * 6.3, l = 16 + rnd() * 18, w = 4 + rnd() * 3;
    final dx = math.cos(a) * l, dy = math.sin(a).abs() * l;
    d
      ..moveTo(x, yy)
      ..quadraticBezierTo(x + dx * .5 - w, yy + dy * .5 + w, x + dx, yy + dy)
      ..quadraticBezierTo(x + dx * .5 + w, yy + dy * .5 - w, x, yy)
      ..close();
  }
  tela.drawPath(d, _tinta(cor));
}

const _margem = .22;

/// Jardim: céu, lua, morro, lago, lanterna, pedras e juncos. Devolve o sorteio, que as flores continuam.
Sorteio pintarJardim(
  Canvas tela,
  double w,
  double h, {
  required Offset lua,
  required double raio,
  required double agua,
}) {
  final rnd = Sorteio(11);
  final x0 = -_margem * w, x1 = (1 + _margem) * w, y0 = -_margem * h, y1 = (1 + _margem) * h, g = h - agua;
  final reflexos = <(Path, double)>[];
  for (var i = 0; i < 26; i++) {
    final t = i / 26, y = agua + 8 + t * g * .92;
    final larg = (26 + 92 * math.sin(math.pi * (.18 + t * .7))) * (.55 + rnd() * .7);
    final x = lua.dx + (rnd() - .5) * 46;
    final p = Path();
    _petala(p, x, y, larg * .62, .028 + .02 * rnd());
    reflexos.add((p, ((.75 - t * .55) * 10).round() / 10));
  }
  final ondas = Path();
  for (var i = 0; i < 22; i++) {
    final y = agua + 10 + rnd() * g, larg = 30 + rnd() * 90, x = x0 + rnd() * (x1 - x0);
    _petala(ondas, x, y, larg, .014);
  }
  final lx = .155 * w, ly = agua + g * .42, e = math.min(1.0, g / 300);
  final juncos = Path();
  for (var i = 0; i < 46; i++) {
    final x = i.isOdd ? w * (.8 + rnd() * .34) : w * (-.14 + rnd() * .22);
    final alt = 60 + rnd() * 120 * e, dx = (rnd() - .5) * 60;
    juncos
      ..moveTo(x, y1)
      ..quadraticBezierTo(x, h - alt * .6, x + dx, h - alt)
      ..quadraticBezierTo(x + 4, h - alt * .5, x + 5, y1)
      ..close();
  }

  final ceu = Rect.fromLTRB(x0, y0, x1, agua + 2);
  tela.drawRect(
    ceu,
    _deCimaABaixo(ceu, const [(0, 0x0b0a10, 1), (.38, 0x171424, 1), (.66, 0x2e2850, 1), (.8, 0x4a4179, 1)]),
  );
  final estrelas = Path();
  for (var i = 0; i < 26; i++) {
    final x = rnd() * w, y = rnd() * agua * .6;
    _petala(estrelas, x, y, .7 + rnd() * .9, 1);
  }
  tela.drawPath(estrelas, _tinta(0xF5F4F8, .5));

  final halo = Rect.fromCircle(center: lua, radius: raio * 1.75), disco = Rect.fromCircle(center: lua, radius: raio);
  tela
    ..drawOval(halo, _doCentro(halo, const [(.55, 0xB8ADDE, .2), (.78, 0xB8ADDE, .07), (1, 0xB8ADDE, 0)]))
    ..drawOval(disco, _tinta(0x0F0D13, .35))
    ..drawOval(disco, _deCimaABaixo(disco, const [(0, 0xd9d1f2, .62), (.45, 0xB8ADDE, .3), (1, 0xB8ADDE, .05)]));

  final passo = w * .24;
  final morro = Path()..moveTo(x0, agua + 40);
  morro.lineTo(x0, agua - 92 * rnd());
  for (var x = x0; x < x1; x += passo) {
    final cy = agua - 92 * (.45 + rnd() * .75);
    morro.quadraticBezierTo(x + passo / 2, cy, x + passo, agua - 92 * rnd() * .5);
  }
  morro
    ..lineTo(x1 + passo, agua + 40)
    ..close();
  tela.drawPath(morro, _tinta(0x342d5a));
  final copas = Path();
  for (var x = x0; x < x1; x += 16) {
    final k = 20 * (.7 + rnd() * .7);
    _petala(copas, x, agua - 26 * rnd(), k, .8);
  }
  copas.addRect(Rect.fromLTRB(x0, agua - 26 * .3, x1, agua + 6));
  tela.drawPath(copas, _tinta(0x1f1a33));
  final nevoa = Rect.fromCenter(center: Offset(w * .32, agua - 8), width: w * 1.4, height: 84);
  tela.drawOval(nevoa, _doCentro(nevoa, const [(0, 0x8f84bd, .34), (1, 0x8f84bd, 0)]));

  final lago = Rect.fromLTRB(x0, agua, x1, y1);
  tela.drawRect(lago, _deCimaABaixo(lago, const [(0, 0x453d72, 1), (.25, 0x262140, 1), (1, 0x0d0b12, 1)]));
  for (final (p, o) in reflexos) {
    tela.drawPath(p, _tinta(0xcfc6ee, o));
  }
  tela.drawPath(ondas, _tinta(0xB8ADDE, .16));

  void rocha(double x, double y, double l, double a) {
    final p = Path()
      ..moveTo(x - l, y)
      ..quadraticBezierTo(x - l * .9, y - a * .8, x - l * .25, y - a)
      ..quadraticBezierTo(x + l * .55, y - a * 1.05, x + l * .85, y - a * .4)
      ..quadraticBezierTo(x + l, y - a * .1, x + l, y)
      ..close();
    tela.drawPath(p, _deCimaABaixo(p.getBounds(), const [(0, 0x4d4574, 1), (.3, 0x1f1b2c, 1), (1, 0x0d0b12, 1)]));
  }

  rocha(lx + 8, ly + 12 * e, 78 * e, 34 * e);
  tela
    ..save()
    ..translate(lx, ly)
    ..scale(e);
  _lanterna(tela);
  tela.restore();
  final brilho = Path();
  _petala(brilho, lx, ly + 34 * e, 26, .09);
  _petala(brilho, lx + 4, ly + 50 * e, 18, .09);
  _petala(brilho, lx - 3, ly + 64 * e, 12, .1);
  tela.drawPath(brilho, _tinta(0xffdca0, .38));
  rocha(w * .9, agua + g * .5, 96 * e, 58 * e);
  rocha(w * .76, agua + g * .56, 40 * e, 22 * e);
  rocha(w * .06, h + 6, 120 * e, 62 * e);
  tela.drawPath(juncos, _tinta(0x08070b));
  return rnd;
}

void _lanterna(Canvas tela) {
  final luz = Rect.fromCircle(center: const Offset(0, -92), radius: 120);
  tela.drawOval(luz, _doCentro(luz, const [(0, 0xffd590, .34), (1, 0xffd590, 0)]));
  final corpo = Path()
    ..moveTo(-13, 0)
    ..lineTo(-9, -62)
    ..lineTo(9, -62)
    ..lineTo(13, 0)
    ..close()
    ..moveTo(-30, -62)
    ..quadraticBezierTo(0, -74, 30, -62)
    ..lineTo(24, -56)
    ..lineTo(-24, -56)
    ..close();
  _caixa(corpo, -24, -108, 48, 38);
  tela.drawPath(corpo, _tinta(0x17141f));
  final janelas = Path();
  _caixa(janelas, -15, -103, 13, 28);
  _caixa(janelas, 2, -103, 13, 28);
  tela.drawPath(janelas, _tinta(0xffe4b0));
  final telhado = Path()
    ..moveTo(-50, -106)
    ..quadraticBezierTo(-20, -118, -9, -140)
    ..lineTo(9, -140)
    ..quadraticBezierTo(20, -118, 50, -106)
    ..quadraticBezierTo(30, -112, 0, -112)
    ..quadraticBezierTo(-30, -112, -50, -106)
    ..close()
    ..moveTo(-6, -140)
    ..quadraticBezierTo(0, -160, 6, -140)
    ..close();
  tela.drawPath(telhado, _tinta(0x221e2e));
  final beira = Path()
    ..moveTo(-50, -106)
    ..quadraticBezierTo(-20, -118, -9, -140);
  tela.drawPath(beira, _traco(0x6d62a0, 1.5));
}

/// Um plano de flores e até onde ele desce.
typedef PlanoDeFlores = ({void Function(Canvas) pintar, double fundo});

/// Os três planos de glicínia que balançam por cima do jardim. [rnd] é o sorteio que o jardim
/// devolveu: as flores continuam a mesma sequência.
List<PlanoDeFlores> floresDoJardim(Sorteio rnd, double w, double h) {
  final q = (w / 62).round(), planos = <PlanoDeFlores>[];
  for (var k = 0; k < 3; k++) {
    final lista = <Cacho>[];
    for (var i = k; i < q; i += 3) {
      final x = (i + .5) * (w / q) + (rnd() - .5) * 22, borda = (x / w - .5).abs() * 2;
      final y = -26 - rnd() * 20;
      final comprimento = (70 + 330 * math.pow(borda, 2.6)) * (.78 + rnd() * .4) * math.min(1, h / 1250);
      lista.add((x: x, y: y, comprimento: comprimento, largura: 40 + rnd() * 18));
    }
    final gravador = PictureRecorder(), tela = Canvas(gravador);
    if (k == 0) {
      _caramanchao(tela, w, h);
      _folhagem(tela, rnd, -.2 * w, w * 1.2, -58, 46, 210, 0x1d182c);
    } else if (k == 2) {
      _folhagem(tela, rnd, -.2 * w, w * 1.2, -52, 34, 120, 0x2a2342);
    }
    final c = _cachos(rnd, lista);
    tela.drawPath(c.hastes, _traco(0x2b2540, 2));
    final tons = k == 0
        ? const [0x2f2950, 0x51487d, 0x7b70aa, 0xaba0d6]
        : const [0x3f3768, 0x6d62a0, 0x9c90c9, 0xd5cdee];
    for (var i = 0; i < 4; i++) {
      tela.drawPath(c.tons[i], _tinta(tons[i]));
    }
    final desenho = gravador.endRecording();
    final fundo = [for (final tom in c.tons) tom.getBounds().bottom].reduce(math.max);
    planos.add((pintar: (tela) => tela.drawPicture(desenho), fundo: fundo));
  }
  return planos;
}

void _caramanchao(Canvas tela, double w, double h) {
  final x0 = -_margem * w, l = w * 1.44, alto = -.24 * h, ripas = Path(), fios = Path();
  for (var i = 0; i <= 9; i++) {
    final x = x0 + (l * i) / 9;
    ripas.addRect(Rect.fromLTRB(x, alto, x + 13, -34));
    _linha(fios, Offset(x + 2, alto), Offset(x + 2, -34));
  }
  tela
    ..drawPath(ripas, _tinta(0x1b1626))
    ..drawPath(fios, _traco(0x4b4273, 1.6))
    ..drawRect(Rect.fromLTWH(x0, -62, l, 19), _tinta(0x241e34))
    ..drawLine(Offset(x0, -60.5), Offset(x0 + l, -60.5), _traco(0x6d62a0, 2));
}

/// A porta de entrada em três partes: o papel, a sombra das flores nele e a madeira por cima.
({void Function(Canvas) papel, void Function(Canvas) sombra, void Function(Canvas) madeira}) portaDeEntrada(
  double w,
  double h,
) {
  const b = 26.0;
  final rnd = Sorteio(5), folha = Offset.zero & Size(w, h);
  final base = math.max(120.0, h * .125), yb = h - base, cw = (w - 2 * b) / 3;
  final linhas = math.max(1, ((yb - b) / (cw * .72)).round()), rh = (yb - b) / linhas;
  final grade = Path(), veios = Path();
  for (var i = 1; i < 3; i++) {
    grade.addRect(Rect.fromLTRB(b + i * cw - 3.5, b, b + i * cw + 3.5, yb));
  }
  for (var j = 1; j < linhas; j++) {
    grade.addRect(Rect.fromLTRB(b, b + j * rh - 3.5, w - b, b + j * rh + 3.5));
  }
  for (var i = 0; i < 9; i++) {
    final y = yb + 30 + (i * (base - 50)) / 9, y1 = y + rnd() * 10 - 5, y2 = y + rnd() * 6;
    veios
      ..moveTo(b + 14, y)
      ..quadraticBezierTo(w * .35, y1, w * .6, y2)
      ..quadraticBezierTo(w * .85, 2 * y2 - y1, w - b - 14, y);
  }
  const onde = [.16, .3, .47, .72, .9], tamanho = [.5, .3, .2, .36, .58];
  final flores = _cachos(rnd, [
    for (var i = 0; i < 5; i++) (x: w * onde[i], y: -20, comprimento: h * tamanho[i], largura: 66),
  ]);
  final sombra = Path();
  for (final tom in flores.tons) {
    sombra.addPath(tom, Offset.zero);
  }
  final puxador = Offset(w - b - 34, b + (linhas * .52).round() * rh + 8);
  return (
    papel: (tela) => tela
      ..drawRect(folha, _deCimaABaixo(folha, const [(0, 0xcdbfa4, 1), (.4, 0xe6dcc6, 1), (1, 0xc9baa0, 1)]))
      ..drawRect(
        folha,
        _doCentro(folha, const [(0, 0xfff2d2, .95), (.5, 0xffecc4, .4), (1, 0xffecc4, 0)], cy: .42, raio: .62),
      ),
    sombra: (tela) => tela.drawPath(sombra, _tinta(0x4b4260, .42)),
    madeira: (tela) {
      final topo = Rect.fromLTRB(b, b, w - b, b + 16);
      final moldura = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(folha)
        ..addRect(Rect.fromLTRB(b, b, w - b, yb));
      tela
        ..drawPath(grade, _tinta(0x3b3027))
        ..drawRect(topo, _deCimaABaixo(topo, const [(0, 0x000000, .28), (1, 0x000000, 0)]))
        ..drawPath(moldura, _deCimaABaixo(folha, const [(0, 0x3b3027, 1), (.5, 0x4a3c30, 1), (1, 0x2a221b, 1)]))
        ..drawRect(Rect.fromLTWH(b + 6, yb + 18, w - 2 * b - 12, base - 40), _tinta(0x2a221b))
        ..drawPath(veios, _traco(0x55463a, 1.4, .7))
        ..drawLine(Offset.zero, Offset(0, h), _traco(0x6a5746, 3))
        ..drawLine(Offset(w, 0), Offset(w, h), _traco(0x6a5746, 3))
        ..drawLine(Offset(b, yb + 2), Offset(w - b, yb + 2), _traco(0x6a5746, 2))
        ..drawRRect(RRect.fromRectAndRadius(puxador & const Size(20, 92), const Radius.circular(3)), _tinta(0x2a221b))
        ..drawRRect(
          RRect.fromRectAndRadius((puxador + const Offset(4, 4)) & const Size(12, 84), const Radius.circular(2)),
          _tinta(0x15100c),
        );
    },
  );
}

/// Cores de uma sala.
typedef TonsDaSala = ({
  int parede,
  int parede2,
  int chao,
  int chao2,
  int teto,
  int madeira,
  int fio,
  int luz,
  int barra,
  double papel,
});

const TonsDaSala salaVioleta = (
  parede: 0x241f35,
  parede2: 0x1f1a2e,
  chao: 0x3b3560,
  chao2: 0x2a2545,
  teto: 0x110e1a,
  madeira: 0x0c0a11,
  fio: 0x6d62a0,
  luz: 0xB8ADDE,
  barra: 0x15111d,
  papel: .13,
);
const TonsDaSala salaMarrom = (
  parede: 0x2f271f,
  parede2: 0x3a3026,
  chao: 0x5a4e3c,
  chao2: 0x43392c,
  teto: 0x17120e,
  madeira: 0x1c1510,
  fio: 0x8a7562,
  luz: 0xffe0a8,
  barra: 0x2b2740,
  papel: .16,
);

/// O vão por onde a câmera passa, em fração da tela, e a altura do ponto de fuga.
const vaoDaSala = Rect.fromLTRB(.2, .26, .8, .8);
const alturaDaFuga = .47;

/// Um cômodo com o vão furado: parede, chão, teto e lados correndo para o ponto de fuga.
void pintarSala(Canvas tela, double w, double h, TonsDaSala t) {
  final fuga = Offset(w / 2, alturaDaFuga * h);
  final r = Rect.fromLTRB(.11 * w, .15 * h, .89 * w, vaoDaSala.bottom * h);
  final v = Rect.fromLTRB(vaoDaSala.left * w, vaoDaSala.top * h, vaoDaSala.right * w, vaoDaSala.bottom * h);
  final tudo = Rect.fromLTWH(-1.3 * w, -1.3 * h, 3.6 * w, 3.6 * h);
  Offset f(double x, double y, double q) => fuga + (Offset(x, y) - fuga) * q;
  Offset fp(Offset p, double q) => f(p.dx, p.dy, q);
  final a = r.topLeft, b = r.topRight, c = r.bottomRight, d = r.bottomLeft;
  const q = [1.0, 1.2, 1.5, 1.95, 2.7, 3.6];
  final tatami = Path(), juntas = Path(), vigas = Path(), postes = Path(), papel = Path();
  for (var i = 0; i < 5; i++) {
    for (var j = 0; j < 4; j++) {
      if ((i + j).isEven) continue;
      final xa = r.left + r.width * j / 4, xb = r.left + r.width * (j + 1) / 4;
      _poligono(tatami, [
        f(xa, r.bottom, q[i]),
        f(xb, r.bottom, q[i]),
        f(xb, r.bottom, q[i + 1]),
        f(xa, r.bottom, q[i + 1]),
      ]);
    }
    _linha(juntas, fp(d, q[i]), fp(c, q[i]));
    _linha(vigas, fp(a, q[i]), fp(b, q[i]));
    _linha(postes, fp(a, q[i]), fp(d, q[i]));
    _linha(postes, fp(b, q[i]), fp(c, q[i]));
    final ya = r.top + r.height * .24, yb = r.top + r.height * .8, vao = q[i + 1] - q[i];
    for (final x in [r.left, r.right]) {
      for (var col = 0; col < 3; col++) {
        for (var lin = 0; lin < 5; lin++) {
          final qa = q[i] + vao * (.1 + col * .28), qb = qa + vao * .25;
          final y0 = ya + ((yb - ya) * lin) / 5, y1 = ya + ((yb - ya) * (lin + .9)) / 5;
          _poligono(papel, [f(x, y0, qa), f(x, y0, qb), f(x, y1, qb), f(x, y1, qa)]);
        }
      }
    }
  }
  for (var j = 1; j < 4; j++) {
    final x = r.left + r.width * j / 4;
    _linha(juntas, f(x, r.bottom, 1), f(x, r.bottom, 3.6));
  }
  final ranma = Path();
  for (var x = v.left + 8; x < v.right - 4; x += 15) {
    ranma.addRect(Rect.fromLTRB(x, r.top + .035 * h, x + 6, v.top - .018 * h));
  }
  final teto = Path(), lados = Path(), chao = Path();
  _poligono(teto, [a, b, fp(b, 3.6), fp(a, 3.6)]);
  _poligono(lados, [a, d, fp(d, 3.6), fp(a, 3.6)]);
  _poligono(lados, [b, c, fp(c, 3.6), fp(b, 3.6)]);
  _poligono(chao, [d, c, fp(c, 3.6), fp(d, 3.6)]);
  Path furado(Rect fora) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(fora)
    ..addRect(v);
  final bandeira = Rect.fromLTWH(v.left, r.top + .03 * h, v.width, v.top - r.top - .045 * h);
  final batente = Rect.fromLTRB(v.left - 15, v.top - .016 * h, v.right + 15, v.bottom);
  tela
    ..drawPath(teto, _tinta(t.teto))
    ..drawPath(vigas, _traco(t.madeira, 13))
    ..drawPath(lados, _tinta(t.parede))
    ..drawPath(papel, _tinta(t.luz, t.papel))
    ..drawPath(postes, _traco(t.madeira, 16))
    ..drawPath(chao, _deCimaABaixo(chao.getBounds(), [(0, t.chao2, 1), (1, t.chao, 1)]))
    ..drawPath(tatami, _tinta(0xffffff, .035))
    ..drawPath(juntas, _traco(t.barra, 5, .8))
    ..drawPath(chao, _emVolta(Offset(fuga.dx, v.bottom), h * .42, [(0, t.luz, .5), (.35, t.luz, .16), (1, t.luz, 0)]))
    ..drawPath(furado(r), _tinta(t.parede2))
    ..drawRect(bandeira, _deCimaABaixo(bandeira, [(0, t.luz, .55), (1, t.luz, .25)]))
    ..drawPath(ranma, _tinta(t.madeira))
    ..drawPath(furado(batente), _tinta(t.madeira))
    ..drawLine(Offset(r.left, r.top + .028 * h), Offset(r.right, r.top + .028 * h), _traco(t.fio, 2.5))
    ..drawLine(batente.topLeft, batente.topRight, _traco(t.fio, 2.5))
    ..drawPath(furado(tudo), _emVolta(fuga, h * .75, const [(.3, 0x000000, 0), (1, 0x000000, .62)]));
}

/// Folha com lua e capim pintados; `lado` é -1 na esquerda e 1 na direita.
void pintarFolhaPintada(Canvas tela, double w, double h, int lado) {
  final rnd = Sorteio(21 + lado), folha = Offset.zero & Size(w, h), capim = Path(), espigas = Path();
  for (var i = 0; i < 17; i++) {
    final bx = rnd() * w, a = h * (.22 + rnd() * .33), dx = (rnd() - .35) * 90;
    capim
      ..moveTo(bx, h)
      ..quadraticBezierTo(bx, h - a * .6, bx + dx, h - a);
    for (var k = 0; k < 9; k++) {
      _petala(espigas, bx + dx + k * 2.2, h - a + k * 3 - 14, 4.2 - k * .25, 1.6);
    }
  }
  final lua = Rect.fromCircle(center: Offset(lado < 0 ? w : 0, h * .36), radius: w * .52);
  final puxador = Offset(lado < 0 ? w - 26 : 26, h * .56);
  tela
    ..save()
    ..clipRect(folha)
    ..drawRect(folha, _deCimaABaixo(folha, const [(0, 0x2f2a52, 1), (.6, 0x4c4480, 1), (1, 0x6a5f9a, 1)]))
    ..drawOval(lua, _deCimaABaixo(lua, const [(0, 0xf3edff, 1), (1, 0xb8adde, 1)]))
    ..drawPath(capim, _traco(0xd9c79a, 2.4, .85))
    ..drawPath(espigas, _tinta(0xecdcb2))
    ..drawRect(folha.deflate(4), _traco(0x120e16, 9))
    ..drawCircle(puxador, 10, _tinta(0xc9b27a))
    ..drawCircle(puxador, 6, _tinta(0x3b3027))
    ..restore();
}

/// Folha de papel com luz violeta por trás.
void pintarFolhaDePapel(Canvas tela, double w, double h) {
  const madeira = 0x15111d;
  final folha = Offset.zero & Size(w, h), y1 = h * .84, grade = Path();
  for (var i = 1; i < 3; i++) {
    _caixa(grade, w * i / 3 - 2, 0, 4, y1);
  }
  for (var j = 1; j < 7; j++) {
    _caixa(grade, 0, y1 * j / 7 - 2, w, 4);
  }
  grade.addRect(Rect.fromLTRB(0, y1, w, h));
  tela
    ..save()
    ..clipRect(folha)
    ..drawRect(folha, _deCimaABaixo(folha, const [(0, 0xcfc6ee, 1), (1, 0x8f84bd, 1)]))
    ..drawPath(grade, _tinta(madeira))
    ..drawRect(folha.deflate(4), _traco(madeira, 9))
    ..restore();
}
