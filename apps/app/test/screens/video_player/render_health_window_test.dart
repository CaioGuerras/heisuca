import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/screens/video_player/render_health_window.dart';

RenderHealthSample sample(double position, int? drops, {bool frame = true, bool active = true, double? fps = 24}) =>
    RenderHealthSample(active: active, hasFrame: frame, positionSeconds: position, droppedFrames: drops, fps: fps);

void main() {
  test('perdas da abertura não interrompem um vídeo que voltou a avançar normalmente', () {
    final window = RenderHealthWindow();
    expect(window.observe(sample(3.5, 90)), RenderHealth.warmingUp);
    expect(window.observe(sample(11.5, 90)), RenderHealth.healthy);
  });

  test('retomada longa não esconde perdas persistentes na janela atual', () {
    final window = RenderHealthWindow();
    expect(window.observe(sample(1200, 0)), RenderHealth.warmingUp);
    expect(window.observe(sample(1208, 80)), RenderHealth.suspect);
    expect(window.observe(sample(1216, 160)), RenderHealth.stalled);
  });

  test('uma amostra sem primeiro quadro ainda permite a abertura se recuperar', () {
    final window = RenderHealthWindow();
    expect(window.observe(sample(0, 0, frame: false)), RenderHealth.suspect);
    expect(window.observe(sample(8, 0)), RenderHealth.warmingUp);
    expect(window.observe(sample(16, 0)), RenderHealth.healthy);
  });

  test('chegada do primeiro quadro parado em zero recebe uma janela própria', () {
    final window = RenderHealthWindow();
    window.observe(sample(0, 0, frame: false));
    expect(window.observe(sample(0, 0)), RenderHealth.warmingUp);
    expect(window.observe(sample(8, 0)), RenderHealth.healthy);
  });

  test('falta persistente de primeiro quadro confirma o travamento', () {
    final window = RenderHealthWindow();
    expect(window.observe(sample(0, 0, frame: false)), RenderHealth.suspect);
    expect(window.observe(sample(0, 0, frame: false)), RenderHealth.stalled);
  });

  test('imagem congelada após o primeiro quadro também é detectada', () {
    final window = RenderHealthWindow();
    window.observe(sample(3.5, 0));
    expect(window.observe(sample(3.5, 0)), RenderHealth.suspect);
    expect(window.observe(sample(3.5, 0)), RenderHealth.stalled);
  });

  test('uma janela ruim seguida de recuperação dispensa o aviso', () {
    final window = RenderHealthWindow();
    window.observe(sample(8, 0));
    expect(window.observe(sample(16, 80)), RenderHealth.suspect);
    expect(window.observe(sample(24, 80)), RenderHealth.healthy);
    expect(window.observe(sample(32, 160)), RenderHealth.suspect);
  });

  test('pausa e buffering descartam o histórico', () {
    final window = RenderHealthWindow();
    window.observe(sample(8, 0));
    window.observe(sample(16, 80));
    expect(window.observe(sample(16, 80, active: false)), RenderHealth.inactive);
    expect(window.observe(sample(16, 80)), RenderHealth.warmingUp);
    expect(window.observe(sample(24, 80)), RenderHealth.healthy);
  });

  test('contador reiniciado ou seek para trás começa nova medição', () {
    final window = RenderHealthWindow();
    window.observe(sample(100, 500));
    expect(window.observe(sample(108, 0)), RenderHealth.warmingUp);
    expect(window.observe(sample(10, 0)), RenderHealth.warmingUp);
    expect(window.observe(sample(18, 0)), RenderHealth.healthy);
  });

  test('estatísticas ausentes ou FPS inválido não inventam perdas', () {
    for (final fps in [null, 0.0, double.nan, double.infinity]) {
      final window = RenderHealthWindow();
      window.observe(sample(8, null, fps: fps));
      expect(window.observe(sample(16, 1000, fps: fps)), RenderHealth.healthy);
    }
  });

  test('limite de 30 por cento e amostra mínima de 48 quadros', () {
    final window = RenderHealthWindow();
    window.observe(sample(0, 0));
    expect(window.observe(sample(1, 20)), RenderHealth.healthy);
    expect(window.observe(sample(11, 92)), RenderHealth.healthy); // 72/240 = 30 %.
  });
  test('seek ou mudança de velocidade invalida explicitamente a janela', () {
    final window = RenderHealthWindow();
    window.observe(sample(100, 0));
    window.observe(sample(108, 80));
    window.reset();
    expect(window.observe(sample(1200, 80)), RenderHealth.warmingUp);
    expect(window.observe(sample(1208, 80)), RenderHealth.healthy);
  });
}
