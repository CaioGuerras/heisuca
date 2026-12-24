import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A cena atrás da prévia da legenda: um barqueiro na névoa, ao entardecer, em tons de tinta.
///
/// É desenho do app, e não quadro de filme: não depende de rede nem de arte de terceiros. O claro fica
/// de propósito onde a legenda cai, porque é ali que a sombra e a caixa mostram para que servem.
/// Igual em todos os temas: o vídeo também não muda com eles.
class CenaDaPrevia extends StatelessWidget {
  const CenaDaPrevia({super.key});

  @override
  Widget build(BuildContext context) => const RepaintBoundary(
    child: CustomPaint(painter: _Cena(), child: SizedBox.expand()),
  );
}

class _Cena extends CustomPainter {
  const _Cena();

  static const _tinta = Color(0xFF1C1F1F);

  @override
  void paint(Canvas canvas, Size size) {
    final Size(width: l, height: a) = size;
    final tudo = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(tudo);

    _faixa(canvas, tudo, const [
      (0, Color(0xFF1B1E1F)),
      (0.22, Color(0xFF3E4442)),
      (0.44, Color(0xFF8A8C80)),
      (0.60, Color(0xFFCDBFA2)),
      (0.74, Color(0xFFC6BEAB)),
      (0.90, Color(0xFF9C9C90)),
      (1, Color(0xFF6B706A)),
    ]);

    final sol = Offset(l * 0.70, a * 0.47);
    canvas
      ..drawCircle(
        sol,
        a * 0.34,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0x66F2DDB2), Color(0x00F2DDB2)],
          ).createShader(Rect.fromCircle(center: sol, radius: a * 0.34)),
      )
      ..drawCircle(sol, a * 0.062, Paint()..color = const Color(0xFFF3E3C2));

    _serra(canvas, size, base: 0.60, altura: 0.17, fase: 0.9, passo: 2.3, cor: const Color(0xFF8B8E84), fim: 0.72);
    _serra(canvas, size, base: 0.66, altura: 0.25, fase: 2.5, passo: 1.6, cor: const Color(0xFF5D645F), fim: 0.76);
    _nevoa(canvas, Rect.fromLTRB(-l * 0.2, a * 0.56, l * 0.75, a * 0.74));
    _nevoa(canvas, Rect.fromLTRB(l * 0.35, a * 0.62, l * 1.25, a * 0.80));
    _barqueiro(canvas, Offset(l * 0.27, a * 0.735), a * 0.17);
    _margem(canvas, size);
    canvas.restore();
  }

  static void _faixa(Canvas canvas, Rect onde, List<(double, Color)> cores) => canvas.drawRect(
    onde,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: [for (final (parada, _) in cores) parada],
        colors: [for (final (_, cor) in cores) cor],
      ).createShader(onde),
  );

  /// Uma linha de montanhas que se desfaz na névoa em [fim]. As medidas são frações da altura.
  static void _serra(
    Canvas canvas,
    Size size, {
    required double base,
    required double altura,
    required double fase,
    required double passo,
    required Color cor,
    required double fim,
  }) {
    final Size(width: l, height: a) = size;
    final crista = Path()..moveTo(0, a * fim);
    const partes = 90;
    for (var i = 0; i <= partes; i++) {
      final x = i / partes;
      final grande = 1 - math.sin(x * passo * math.pi + fase).abs();
      final media = 1 - math.sin(x * passo * 2.7 * math.pi + fase * 1.7).abs();
      final aspera = math.sin(x * 61 + fase * 5) * 0.5 + math.sin(x * 113 + fase) * 0.5;
      crista.lineTo(l * x, a * (base - altura * (0.74 * grande + 0.22 * media + 0.03 * aspera)));
    }
    crista
      ..lineTo(l, a * fim)
      ..close();
    final area = Rect.fromLTRB(0, a * (base - altura), l, a * fim);
    canvas.drawPath(
      crista,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.35, 1],
          colors: [cor, cor.withValues(alpha: 0.86), cor.withValues(alpha: 0)],
        ).createShader(area),
    );
  }

  static void _nevoa(Canvas canvas, Rect onde) => canvas.drawOval(
    onde,
    Paint()
      ..color = const Color(0x59E4DAC4)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, onde.height * 0.22),
  );

  /// O barco com a pessoa de pé e a vara, com a proa em [pe] mais [tamanho] para a direita.
  static void _barqueiro(Canvas canvas, Offset pe, double tamanho) {
    final t = tamanho;
    final cheio = Paint()..color = _tinta;
    canvas
      ..save()
      ..translate(pe.dx, pe.dy)
      ..drawOval(
        Rect.fromCenter(center: Offset(0, t * 0.17), width: t * 1.7, height: t * 0.10),
        Paint()
          ..color = const Color(0x4D1C1F1F)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, t * 0.05),
      )
      ..drawPath(
        Path()
          ..moveTo(-t * 0.86, -t * 0.06)
          ..quadraticBezierTo(0, t * 0.10, t * 0.92, -t * 0.12)
          ..quadraticBezierTo(t * 0.55, t * 0.17, 0, t * 0.17)
          ..quadraticBezierTo(-t * 0.58, t * 0.17, -t * 0.86, -t * 0.06)
          ..close(),
        cheio,
      )
      ..drawPath(
        Path()
          ..moveTo(-t * 0.40, t * 0.06)
          ..quadraticBezierTo(-t * 0.42, -t * 0.30, -t * 0.27, -t * 0.47)
          ..quadraticBezierTo(-t * 0.12, -t * 0.36, -t * 0.11, t * 0.07)
          ..close(),
        cheio,
      )
      ..drawPath(
        Path()
          ..moveTo(-t * 0.46, -t * 0.47)
          ..quadraticBezierTo(-t * 0.30, -t * 0.55, -t * 0.25, -t * 0.68)
          ..quadraticBezierTo(-t * 0.18, -t * 0.55, -t * 0.03, -t * 0.45)
          ..quadraticBezierTo(-t * 0.25, -t * 0.40, -t * 0.46, -t * 0.47)
          ..close(),
        cheio,
      )
      ..drawLine(
        Offset(-t * 0.60, t * 0.30),
        Offset(t * 0.12, -t * 0.86),
        Paint()
          ..color = _tinta
          ..strokeWidth = math.max(1, t * 0.022)
          ..strokeCap = StrokeCap.round,
      )
      ..restore();
  }

  /// O capim da margem, escuro, fechando o canto de baixo à direita.
  static void _margem(Canvas canvas, Size size) {
    final Size(width: l, height: a) = size;
    canvas.drawPath(
      Path()
        ..moveTo(l * 0.62, a * 1.01)
        ..quadraticBezierTo(l * 0.82, a * 0.95, l * 1.01, a * 0.86)
        ..lineTo(l * 1.01, a * 1.01)
        ..close(),
      Paint()..color = _tinta,
    );
    for (var i = 0; i < 17; i++) {
      final sorte = (math.sin(i * 12.9898) * 43758.5453) % 1;
      final x = l * (0.80 + 0.21 * i / 16);
      final alto = a * (0.10 + 0.20 * sorte + 0.10 * i / 16);
      final vento = a * (0.05 + 0.07 * sorte);
      canvas.drawPath(
        Path()
          ..moveTo(x, a * 0.96)
          ..quadraticBezierTo(x - vento * 0.15, a * 0.96 - alto * 0.6, x - vento, a * 0.96 - alto),
        Paint()
          ..color = _tinta
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = math.max(1, a * 0.006),
      );
    }
  }

  @override
  bool shouldRepaint(_Cena oldDelegate) => false;
}
