enum RenderHealth { warmingUp, inactive, healthy, suspect, stalled }

class RenderHealthSample {
  const RenderHealthSample({
    required this.active,
    required this.hasFrame,
    required this.positionSeconds,
    this.droppedFrames,
    this.fps,
  });

  final bool active;
  final bool hasFrame;
  final double positionSeconds;
  final int? droppedFrames;
  final double? fps;
}

/// Medição de saúde do vídeo, separada dos comandos do player.
class RenderHealthWindow {
  RenderHealthSample? _previous;
  int _unhealthyWindows = 0;

  void reset() {
    _previous = null;
    _unhealthyWindows = 0;
  }

  RenderHealth observe(RenderHealthSample sample) {
    if (!sample.active || !sample.positionSeconds.isFinite) {
      reset();
      return RenderHealth.inactive;
    }
    final previous = _previous;
    _previous = sample;
    if (!sample.hasFrame) return _unhealthy();
    if (previous == null) return RenderHealth.warmingUp;
    if (!previous.hasFrame) {
      _unhealthyWindows = 0;
      return RenderHealth.warmingUp; // O primeiro quadro ganha sua própria janela.
    }

    final progress = sample.positionSeconds - previous.positionSeconds;
    final drops = sample.droppedFrames;
    final previousDrops = previous.droppedFrames;
    // Um seek ou um contador reiniciado começa outra medição. A posição
    // absoluta do filme nunca é o denominador de um contador de sessão.
    if (progress < 0 || (drops != null && previousDrops != null && drops < previousDrops)) {
      _unhealthyWindows = 0;
      return RenderHealth.warmingUp;
    }
    if (progress <= .1) return _unhealthy();

    final fps = sample.fps;
    if (fps != null && fps.isFinite && fps > 0 && drops != null && previousDrops != null) {
      final expected = progress * fps;
      if (expected >= 48 && (drops - previousDrops) / expected > .30) return _unhealthy();
    }
    _unhealthyWindows = 0;
    return RenderHealth.healthy;
  }

  RenderHealth _unhealthy() => ++_unhealthyWindows >= 2 ? RenderHealth.stalled : RenderHealth.suspect;
}
