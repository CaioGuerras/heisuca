import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/heisuca/teste_completo/sem_rastro.dart';
import 'package:heisuca/media/media_backend.dart';
import 'package:heisuca/media/media_kind.dart';
import 'package:heisuca/media/media_server_client.dart';
import 'package:heisuca/mpv/mpv.dart';
import 'package:heisuca/services/local_playback_history.dart';
import 'package:heisuca/services/offline_watch_sync_service.dart';
import 'package:heisuca/services/playback_progress_tracker.dart';
import 'package:heisuca/services/settings_service.dart';

import '../../test_helpers/media_items.dart';
import '../../test_helpers/prefs.dart';

class _Fluxos implements PlayerStreams {
  @override
  Stream<TrackSelection> get track => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Tocando implements Player {
  @override
  PlayerStreams get streams => _Fluxos();

  @override
  PlayerState get state =>
      const PlayerState(playing: true, position: Duration(seconds: 95), duration: Duration(seconds: 100));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Qualquer pedido ao servidor ou à fila é anotado.
class _Servidor implements MediaServerClient {
  final pedidos = <String>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    pedidos.add('${invocation.memberName}');
    return super.noSuchMethod(invocation);
  }
}

class _Fila implements OfflineWatchSyncService {
  final pedidos = <String>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    pedidos.add('${invocation.memberName}');
    return Future<void>.value();
  }
}

void main() {
  final filme = testMediaItem(id: '42', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'X', serverId: 's');

  setUp(() {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    LocalPlaybackHistory.resetForTesting();
  });
  tearDown(SemRastro.desligar);

  test('começa desligado', () => expect(SemRastro.ativo, isFalse));

  test('com o servidor no ar, nada é enviado: nem começo, nem andamento, nem fim', () {
    fakeAsync((relogio) {
      SemRastro.ligar();
      final servidor = _Servidor();
      final tracker = PlaybackProgressTracker(client: servidor, metadata: filme, player: _Tocando());
      servidor.pedidos.clear();

      tracker.startTracking();
      relogio.elapse(const Duration(seconds: 35));
      tracker.sendStoppedProgressOnce();
      relogio.flushMicrotasks();

      expect(servidor.pedidos, isEmpty);
      expect(tracker.stoppedReportDelivered, isTrue, reason: 'não há sessão no servidor para encerrar');
      tracker.dispose();
    });
  });

  test('sem internet, nada fica na fila para enviar depois', () async {
    SemRastro.ligar();
    final fila = _Fila();
    final tracker = PlaybackProgressTracker(
      client: null,
      metadata: filme,
      player: _Tocando(),
      isOffline: true,
      offlineWatchService: fila,
    );

    await tracker.sendProgress('playing');
    await tracker.sendStoppedProgressOnce();

    expect(fila.pedidos, isEmpty);
    tracker.dispose();
  });

  test('o vídeo aberto no teste continua mudo se fechar depois que o teste acabou', () async {
    SemRastro.ligar();
    final fila = _Fila();
    final tracker = PlaybackProgressTracker(
      client: null,
      metadata: filme,
      player: _Tocando(),
      isOffline: true,
      offlineWatchService: fila,
    );
    SemRastro.desligar();

    await tracker.sendStoppedProgressOnce();

    expect(fila.pedidos, isEmpty);
    tracker.dispose();
  });

  test('desligado, o andamento volta a ser guardado', () async {
    final fila = _Fila();
    final tracker = PlaybackProgressTracker(
      client: null,
      metadata: filme,
      player: _Tocando(),
      isOffline: true,
      offlineWatchService: fila,
    );

    await tracker.sendProgress('playing');

    expect(fila.pedidos, isNotEmpty);
    tracker.dispose();
  });

  test('o histórico do aparelho não muda durante o teste', () async {
    SemRastro.ligar();
    await LocalPlaybackHistory.recordPlayback(filme);
    expect(await LocalPlaybackHistory.snapshot(), isEmpty);

    SemRastro.desligar();
    await LocalPlaybackHistory.recordPlayback(filme);
    expect(await LocalPlaybackHistory.snapshot(), isNotEmpty);
  });
}
