import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/mpv/player/player.dart';
import 'package:heisuca/mpv/player/player_state.dart';
import 'package:heisuca/mpv/player/player_stream_controllers.dart';
import 'package:heisuca/mpv/player/player_streams.dart';
import 'package:heisuca/screens/video_player/playback_render_watchdog.dart';

class _Player with PlayerStreamControllersMixin implements Player {
  @override
  PlayerState state = const PlayerState(playing: true, hasRenderedFrame: true);
  @override
  String playerType = 'mpv';
  @override
  Duration get currentPosition => state.position;
  @override
  late final PlayerStreams streams = createStreams();
  final properties = <String, String?>{'frame-drop-count': '0', 'container-fps': '24', 'hwdec-current': 'mediacodec'};
  final writes = <(String, String)>[];
  Future<String?> Function(String)? read;
  Future<void> Function()? write;
  int controls = 0;

  @override
  Future<String?> getProperty(String name) async => read == null ? properties[name] : await read!(name);
  @override
  Future<void> setProperty(String name, String value) async {
    writes.add((name, value));
    if (write != null) await write!();
    properties['hwdec-current'] = 'no';
  }

  @override
  Future<void> pause() async => controls++;
  @override
  Future<void> play() async => controls++;
  @override
  Future<void> seek(Duration position) async => controls++;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Case {
  _Case({bool allowRecovery = true, bool podeAdiar = false}) {
    watchdog = PlaybackRenderWatchdog(
      player: player,
      isCurrent: () => current,
      allowSoftwareRecovery: allowRecovery,
      adiar: podeAdiar ? () => janelaFlutuante : null,
      onDecision: (decision, _) => decisions.add(decision),
      onStall: () async => stalls++,
    )..start();
    addTearDown(() async {
      watchdog.cancel();
      await player.closeStreamControllers();
    });
  }
  final player = _Player();
  late final PlaybackRenderWatchdog watchdog;
  bool current = true;
  bool janelaFlutuante = false;
  int stalls = 0;
  final decisions = <String>[];

  Future<void> tick(WidgetTester tester, double position, {int drops = 0, bool frame = true}) async {
    player.state = player.state.copyWith(
      position: Duration(microseconds: (position * 1000000).round()),
      hasRenderedFrame: frame,
    );
    player.properties['frame-drop-count'] = '$drops';
    await tester.pump(const Duration(seconds: 8));
    await tester.pump();
  }
}

void main() {
  testWidgets('abertura com perdas antigas estabiliza sem pausar nem trocar decoder', (tester) async {
    final c = _Case();
    await c.tick(tester, 3.5, drops: 90);
    await c.tick(tester, 11.5, drops: 90);
    await c.tick(tester, 11.5, drops: 300);
    expect(c.decisions, ['warmingUp', 'healthy']);
    expect(c.stalls, 0);
    expect(c.player.writes, isEmpty);
    expect(c.player.controls, 0);
  });

  testWidgets('TV recupera hardware uma vez, sem play, pause ou seek imposto', (tester) async {
    final c = _Case();
    await c.tick(tester, 3.5);
    await c.tick(tester, 3.5);
    await c.tick(tester, 3.5);
    expect(c.player.writes, [('file-local-options/hwdec', 'no')]);
    expect(c.stalls, 0);
    await c.tick(tester, 4);
    await c.tick(tester, 12);
    expect(c.decisions.last, 'healthy');
    expect(c.stalls, 0);
    expect(c.player.controls, 0);
  });

  testWidgets('se software também trava, um único aviso encerra as tentativas', (tester) async {
    final c = _Case();
    for (var i = 0; i < 7; i++) {
      await c.tick(tester, 0, frame: false);
    }
    expect(c.player.writes, [('file-local-options/hwdec', 'no')]);
    expect(c.stalls, 1);
  });

  for (final decoder in ['no', null, 'videotoolbox']) {
    testWidgets('não repete software nem altera decoder desconhecido: $decoder', (tester) async {
      final c = _Case();
      c.player.properties['hwdec-current'] = decoder;
      await c.tick(tester, 0, frame: false);
      await c.tick(tester, 0, frame: false);
      expect(c.player.writes, isEmpty);
      expect(c.stalls, 1);
    });
  }

  testWidgets('na janela flutuante não interrompe; de volta à tela, mede do zero', (tester) async {
    final c = _Case(allowRecovery: false, podeAdiar: true);
    await c.tick(tester, 0, frame: false);
    c.janelaFlutuante = true;
    for (var i = 0; i < 4; i++) {
      await c.tick(tester, 0, frame: false);
    }
    expect(c.stalls, 0);
    expect(c.player.controls, 0);

    c.janelaFlutuante = false;
    await c.tick(tester, 0, frame: false);
    expect(c.stalls, 0);
    await c.tick(tester, 0, frame: false);
    expect(c.stalls, 1);
  });

  testWidgets('ExoPlayer mantém o backend escolhido', (tester) async {
    final c = _Case();
    c.player.playerType = 'exoplayer';
    await c.tick(tester, 0, frame: false);
    await c.tick(tester, 0, frame: false);
    expect(c.player.writes, isEmpty);
    expect(c.stalls, 1);
  });

  testWidgets('fora da TV Android não solicita recuperação por software', (tester) async {
    final c = _Case(allowRecovery: false);
    await c.tick(tester, 0, frame: false);
    await c.tick(tester, 0, frame: false);
    expect(c.player.writes, isEmpty);
    expect(c.stalls, 1);
  });

  testWidgets('recusa do núcleo gera aviso, sem exceção não tratada', (tester) async {
    final c = _Case();
    c.player.write = () async => throw StateError('unsupported property');
    await c.tick(tester, 0, frame: false);
    await c.tick(tester, 0, frame: false);
    expect(c.decisions, contains('softwareRecoveryFailed'));
    expect(c.stalls, 1);
    await c.watchdog.pendingRecovery;
  });

  testWidgets('seek entre amostras descarta perdas anteriores', (tester) async {
    final c = _Case();
    await c.tick(tester, 8);
    await c.tick(tester, 16, drops: 80);
    c.player.playheadJumpController.add(const Duration(seconds: 1200));
    await tester.pump();
    await c.tick(tester, 1200, drops: 80);
    await c.tick(tester, 1208, drops: 80);
    expect(c.decisions.last, 'healthy');
    expect(c.player.writes, isEmpty);
    expect(c.stalls, 0);
  });

  for (final buffering in [false, true]) {
    testWidgets('pausa ou buffering entre amostras não contam como travamento: $buffering', (tester) async {
      final c = _Case();
      await c.tick(tester, 8);
      await c.tick(tester, 16, drops: 80);
      if (buffering) {
        c.player.bufferingController.add(true);
        c.player.bufferingController.add(false);
      } else {
        c.player.playingController.add(false);
        c.player.playingController.add(true);
      }
      await tester.pump();
      await c.tick(tester, 16, drops: 80);
      await c.tick(tester, 24, drops: 80);
      expect(c.player.writes, isEmpty);
      expect(c.stalls, 0);
    });
  }

  testWidgets('estatística ausente ou que falha não fabrica perdas', (tester) async {
    final c = _Case();
    c.player.read = (_) async => throw StateError('property unavailable');
    await c.tick(tester, 8);
    await c.tick(tester, 16);
    expect(c.decisions.last, 'healthy');
    expect(c.player.writes, isEmpty);
  });

  testWidgets('resposta atrasada de decoder não modifica uma fonte substituta', (tester) async {
    final c = _Case();
    final decoder = Completer<String?>();
    c.player.read = (name) async => name == 'hwdec-current' ? decoder.future : c.player.properties[name];
    await c.tick(tester, 0, frame: false);
    await c.tick(tester, 0, frame: false);
    c.current = false;
    c.watchdog.cancel();
    decoder.complete('mediacodec');
    await tester.pump();
    expect(c.player.writes, isEmpty);
    expect(c.stalls, 0);
  });

  testWidgets('escrita já enviada oferece uma barreira para a próxima abertura', (tester) async {
    final c = _Case();
    final write = Completer<void>();
    c.player.write = () => write.future;
    await c.tick(tester, 0, frame: false);
    await c.tick(tester, 0, frame: false);
    var drained = false;
    final drain = c.watchdog.pendingRecovery.then((_) => drained = true);
    c.current = false;
    c.watchdog.cancel();
    await tester.pump();
    expect(drained, isFalse);
    write.complete();
    await tester.pump();
    await drain;
    expect(drained, isTrue);
    expect(c.stalls, 0);
    expect(c.player.controls, 0);
  });

  testWidgets('fim do vídeo encerra o vigia sem recuperação', (tester) async {
    final c = _Case();
    c.player.state = c.player.state.copyWith(completed: true);
    await c.tick(tester, 0, frame: false);
    expect(c.player.writes, isEmpty);
    expect(c.stalls, 0);
  });

  testWidgets('MediaCodec copy também pode abandonar o hardware travado', (tester) async {
    final c = _Case();
    c.player.properties['hwdec-current'] = 'mediacodec-copy';
    await c.tick(tester, 0, frame: false);
    await c.tick(tester, 0, frame: false);
    expect(c.player.writes, [('file-local-options/hwdec', 'no')]);
    expect(c.stalls, 0);
    c.watchdog.cancel();
  });

  testWidgets('estatística pendente tem prazo e não deixa o vigia preso', (tester) async {
    final c = _Case();
    final read = Completer<String?>();
    c.player.read = (_) => read.future;
    await c.tick(tester, 8);
    await tester.pump(const Duration(seconds: 2));
    expect(c.decisions, ['warmingUp']);
    c.watchdog.cancel();
    read.complete('100');
    await tester.pump();
    expect(c.player.writes, isEmpty);
    expect(c.stalls, 0);
  });

  testWidgets('pausa durante a leitura do decoder não retoma nem muda a reprodução', (tester) async {
    final c = _Case();
    final decoder = Completer<String?>();
    c.player.read = (name) async => name == 'hwdec-current' ? decoder.future : c.player.properties[name];
    await c.tick(tester, 0, frame: false);
    await c.tick(tester, 0, frame: false);
    c.player.state = c.player.state.copyWith(playing: false);
    c.player.playingController.add(false);
    await tester.pump();
    decoder.complete('mediacodec');
    await tester.pump();
    await c.tick(tester, 0, frame: false);
    expect(c.player.writes, isEmpty);
    expect(c.stalls, 0);
    expect(c.player.controls, 0);
    c.player.read = null;
    c.player.state = c.player.state.copyWith(playing: true);
    c.player.playingController.add(true);
    await tester.pump();
    await c.tick(tester, 0, frame: false);
    await c.tick(tester, 0, frame: false);
    expect(c.player.writes, [('file-local-options/hwdec', 'no')]);
    c.watchdog.cancel();
  });

  testWidgets('primeiro quadro aos 16 segundos ganha tempo para avançar', (tester) async {
    final c = _Case();
    await c.tick(tester, 0, frame: false);
    await c.tick(tester, 0);
    await c.tick(tester, 8);
    expect(c.decisions.last, 'healthy');
    expect(c.player.writes, isEmpty);
    expect(c.stalls, 0);
  });
}
