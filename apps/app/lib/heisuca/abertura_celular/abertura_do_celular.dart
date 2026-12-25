import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../services/device_performance.dart';
import '../../services/settings_service.dart';
import 'cena_da_abertura.dart';

/// A abertura do celular: inteira na primeira vez depois de instalar ou atualizar, curta nas outras.
/// Um toque pula. A TV e o computador seguem com `HeisucaOpeningSplash`.
class AberturaDoCelular extends StatefulWidget {
  const AberturaDoCelular({super.key, required this.onAnimationFinished, this.preloadFuture});

  /// Chamado uma vez, quando o nome já está na tela e o Início carregou (ou passou o [_teto]).
  final VoidCallback onAnimationFinished;
  final Future<bool>? preloadFuture;

  static const _teto = Duration(seconds: 4);
  static const _chaveDaVersao = 'heisuca.abertura.versao';

  @override
  State<AberturaDoCelular> createState() => _AberturaDoCelularState();
}

class _AberturaDoCelularState extends State<AberturaDoCelular> with SingleTickerProviderStateMixin {
  /// Um instante depois do fim de qualquer das duas versões.
  static const _depoisDoFim = 9.0;
  static const _pulo = .25, _clarear = .18;

  final _quadro = ValueNotifier(0);
  final _fim = Completer<void>();
  late final Ticker _ticker = createTicker(_andar);
  Timer? _limite;
  CenaDaAbertura? _cena;
  bool _comecou = false, _parada = false;

  /// Nulo enquanto não se sabe qual das duas mostrar.
  bool? _curta;
  Duration _antes = Duration.zero;
  double _t = 0, _lacos = 0;

  /// Quanto do pulo já passou, em segundos; nulo enquanto ninguém tocou.
  double? _pulando;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_comecou) return;
    _comecou = true;
    if (DevicePerformance.isReduced || MediaQuery.disableAnimationsOf(context)) {
      _parada = _curta = true;
      _t = _depoisDoFim;
      scheduleMicrotask(_avisar);
      return;
    }
    HapticFeedback.lightImpact();
    unawaited(_comecar());
  }

  Future<void> _comecar() async {
    final inteira = await _primeiraVezNestaVersao();
    if (!mounted) return;
    setState(() => _curta = !inteira);
    _ticker.start();
    // Em aparelho lento a história anda mais devagar que o relógio; o app não espera por ela.
    _limite = Timer(Duration(milliseconds: inteira ? 7800 : 2650), _terminar);
    await _esperar();
  }

  /// Vale a compilação instalada: duas versões de teste podem ter o mesmo número de versão.
  Future<bool> _primeiraVezNestaVersao() async {
    final prefs = SettingsService.instanceOrNull?.prefs;
    if (prefs == null) return false;
    try {
      final app = await PackageInfo.fromPlatform().timeout(const Duration(milliseconds: 500));
      if (app.buildNumber.isEmpty) return false;
      final instalada = '${app.version}+${app.buildNumber}';
      if (prefs.getString(AberturaDoCelular._chaveDaVersao) == instalada) return false;
      unawaited(prefs.setString(AberturaDoCelular._chaveDaVersao, instalada));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _esperar() async {
    final inicio = widget.preloadFuture?.then<void>((_) {}, onError: (_) {});
    await Future.wait([_fim.future, ?inicio?.timeout(AberturaDoCelular._teto, onTimeout: () {})]);
    _avisar();
  }

  void _avisar() {
    if (mounted) widget.onAnimationFinished();
  }

  void _terminar() {
    if (!_fim.isCompleted) _fim.complete();
  }

  void _andar(Duration agora) {
    // Um quadro demorado atrasa a história em vez de engolir um pedaço dela.
    final passo = math.min((agora - _antes).inMicroseconds / 1e6, .05);
    _antes = agora;
    final cena = _cena;
    if (cena == null) return;
    cena.adiantar();
    _lacos += passo;
    final pulando = _pulando;
    if (pulando == null) {
      _t += passo;
      if (_t >= cena.total) _terminar();
    } else if (pulando < _pulo) {
      _pulando = pulando + passo;
      if (_pulando! >= _pulo) _terminar();
    }
    _quadro.value++;
  }

  void _pular() {
    if (_parada || _fim.isCompleted) return;
    _pulando ??= 0;
  }

  void _pintar(Canvas c, CenaDaAbertura cena) {
    final pulo = ((_pulando ?? 0) / _pulo).clamp(0.0, 1.0);
    final area = Offset.zero & cena.tela;
    if (pulo < 1) cena.pintar(c, _t, _lacos);
    if (pulo > 0) {
      if (pulo < 1) c.saveLayer(area, Paint()..color = Color.fromRGBO(0, 0, 0, pulo));
      cena.pintar(c, _depoisDoFim, _lacos);
      if (pulo < 1) c.restore();
    }
    if (!_parada && _lacos < _clarear) {
      c.drawRect(area, Paint()..color = CenaDaAbertura.corDeFundo.withValues(alpha: 1 - _lacos / _clarear));
    }
  }

  CenaDaAbertura _cenaPara(Size tela, double pontosPorPixel, bool curta) {
    final cena = _cena;
    if (cena != null && cena.tela == tela) return cena;
    cena?.dispose();
    return _cena = CenaDaAbertura(tela, pontosPorPixel, curta: curta);
  }

  @override
  void dispose() {
    _limite?.cancel();
    _ticker.dispose();
    _quadro.dispose();
    _cena?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pontosPorPixel = MediaQuery.devicePixelRatioOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Semantics(
        container: true,
        label: 'Heisuca',
        hint: _parada ? null : 'Toque para pular a abertura',
        onTap: _parada ? null : _pular,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: _pular,
          child: ColoredBox(
            color: CenaDaAbertura.corDeFundo,
            child: LayoutBuilder(
              builder: (context, limites) {
                final tela = limites.biggest;
                final curta = _curta;
                // Antes da primeira medida do Android a janela pode vir com tamanho zero.
                if (curta == null || tela.isEmpty || !tela.isFinite) return const SizedBox.expand();
                final cena = _cenaPara(tela, pontosPorPixel, curta);
                return CustomPaint(size: tela, painter: _Pintor((c) => _pintar(c, cena), _quadro));
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Pintor extends CustomPainter {
  _Pintor(this.pintar, Listenable quadro) : super(repaint: quadro);

  final void Function(Canvas) pintar;

  @override
  void paint(Canvas canvas, Size size) => pintar(canvas);

  @override
  bool shouldRepaint(_Pintor antigo) => true;
}
