import 'dart:async';

import '../../mpv/player/player.dart';
import 'render_health_window.dart';

/// Vigia a abertura sem transformar uma oscilação inicial em interrupção.
/// Cada instância pertence a uma tentativa de reprodução.
class PlaybackRenderWatchdog {
  PlaybackRenderWatchdog({
    required this.player,
    required this.isCurrent,
    required this.onStall,
    required this.allowSoftwareRecovery,
    this.onDecision,
    this.hasRendered,
    this.adiar,
  });

  final Player player;
  final bool Function() isCurrent;
  final Future<void> Function() onStall;
  final bool allowSoftwareRecovery;
  final bool Function()? hasRendered;

  /// Verdadeiro enquanto não há como responder a um aviso (janela flutuante): o filme segue e a medição recomeça depois.
  final bool Function()? adiar;
  final void Function(String, Map<String, Object?>)? onDecision;
  final _window = RenderHealthWindow();
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Timer? _timer;
  bool _cancelled = false;
  bool _recoveryTried = false;
  int _epoch = 0;
  Future<void>? _recoveryMutation;

  /// A troca de fonte aguarda uma escrita já enviada ao núcleo nativo.
  Future<void> get pendingRecovery => _recoveryMutation?.catchError((Object _) {}) ?? Future<void>.value();

  bool get _current => !_cancelled && isCurrent();

  void start() {
    if (!_current || _subscriptions.isNotEmpty) return;
    // Pausa/buffering/seek ocorridos ENTRE amostras também invalidam a janela.
    _subscriptions.addAll([
      player.streams.playing.listen((_) => _resetWindow()),
      player.streams.buffering.listen((_) => _resetWindow()),
      player.streams.playheadJump.listen((_) => _resetWindow()),
      player.streams.rate.listen((_) => _resetWindow()),
    ]);
    _schedule();
  }

  void cancel() {
    _cancelled = true;
    _timer?.cancel();
    _timer = null;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
  }

  void _resetWindow() {
    _epoch++;
    _window.reset();
  }

  void _schedule() {
    if (_current) _timer = Timer(const Duration(seconds: 8), () => unawaited(_check()));
  }

  Future<String?> _property(String name) async {
    try {
      return await player.getProperty(name).timeout(const Duration(seconds: 2));
    } catch (_) {
      return null; // Ausência de estatística não prova falha do formato.
    }
  }

  Future<void> _check() async {
    if (!_current) return;
    if (player.state.completed) {
      cancel();
      return;
    }
    if (adiar?.call() ?? false) {
      _resetWindow();
      _schedule();
      return;
    }
    final epoch = _epoch;
    final active = player.state.playing && !player.state.buffering;
    final values = active
        ? await Future.wait(['frame-drop-count', 'container-fps', 'estimated-vf-fps'].map(_property))
        : const <String?>[null, null, null];
    if (!_current) return;
    if (epoch != _epoch) {
      _schedule();
      return;
    }
    final state = player.state;
    if (state.completed) {
      cancel();
      return;
    }
    double? validFps(String? value) {
      final fps = double.tryParse(value ?? '');
      return fps != null && fps.isFinite && fps > 0 ? fps : null;
    }

    final sample = RenderHealthSample(
      active: active && state.playing && !state.buffering,
      hasFrame: hasRendered?.call() ?? state.hasRenderedFrame,
      positionSeconds: player.currentPosition.inMicroseconds / Duration.microsecondsPerSecond,
      droppedFrames: int.tryParse(values[0] ?? ''),
      fps: validFps(values[1]) ?? validFps(values[2]),
    );
    final health = _window.observe(sample);
    onDecision?.call(health.name, {
      'playing': state.playing,
      'buffering': state.buffering,
      'hasRendered': sample.hasFrame,
      'watchdogFrameDropCount': sample.droppedFrames,
      'watchdogFps': sample.fps,
      'watchdogTimePos': sample.positionSeconds,
    });
    if (health == RenderHealth.healthy) {
      cancel(); // A abertura estabilizou; o vigia não vira polling permanente.
      return;
    }
    if (health == RenderHealth.stalled) {
      if (!_recoveryTried && allowSoftwareRecovery && player.playerType == 'mpv') {
        final decoder = await _property('hwdec-current');
        if (!_current) return;
        if (epoch != _epoch || !player.state.isActive || player.state.buffering) {
          _schedule();
          return;
        }
        // Só substitui hardware realmente em uso. Não repete software que
        // já falhou nem altera o decoder de outro backend.
        if (decoder == 'mediacodec' || decoder == 'mediacodec-copy') {
          _recoveryTried = true;
          try {
            // O mpv reinicializa o decoder mantendo a posição. A opção local
            // volta ao valor anterior no próximo arquivo; nenhuma preferência
            // é gravada. O núcleo Android já move software para a saída GL.
            await (_recoveryMutation = player.setProperty('file-local-options/hwdec', 'no'));
            if (!_current) return;
            onDecision?.call('softwareRecovery', {'hwdec': decoder});
            _resetWindow();
            _schedule();
            return;
          } catch (_) {
            if (!_current) return;
            onDecision?.call('softwareRecoveryFailed', {});
          }
        }
      }
      if (!_current || epoch != _epoch || !player.state.isActive || player.state.buffering) {
        _schedule();
        return;
      }
      cancel();
      await onStall();
      return;
    }
    _schedule();
  }
}
