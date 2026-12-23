import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/features/explorar/ligacao.dart';
import 'package:heisuca/features/explorar/tela_explorar.dart';
import 'package:heisuca/media/ids.dart';
import 'package:heisuca/media/library_query.dart';
import 'package:heisuca/media/live_tv_support.dart';
import 'package:heisuca/media/media_backend.dart';
import 'package:heisuca/media/media_item.dart';
import 'package:heisuca/media/media_kind.dart';
import 'package:heisuca/media/media_library.dart';
import 'package:heisuca/media/media_server_client.dart';
import 'package:heisuca/models/livetv_channel.dart';
import 'package:heisuca/models/livetv_program.dart';
import 'package:heisuca/providers/multi_server_provider.dart';
import 'package:heisuca/services/data_aggregation_service.dart';
import 'package:heisuca/services/multi_server_manager.dart';
import 'package:heisuca/utils/media_server_http_client.dart';
import 'package:provider/provider.dart';

import '../../design/componentes/apoio.dart';

/// TV ao vivo de mentira: dois canais.
class _TvAoVivo implements LiveTvSupport {
  int pedidos = 0;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<List<LiveTvChannel>> fetchChannels({String? lineup}) async {
    pedidos++;
    return [
      LiveTvChannel(key: 'c1', title: 'Canal Um', number: '1'),
      LiveTvChannel(key: 'c2', title: 'Canal Dois', number: '2'),
    ];
  }

  /// Guia: o Canal Um está no ar com um episódio; o Canal Dois só tem programa que já acabou.
  @override
  Future<List<LiveTvProgram>> fetchSchedule({DateTime? from, DateTime? to}) async {
    final agora = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return [
      LiveTvProgram(
        title: 'Episódio 3',
        grandparentTitle: 'Topa ou Não Topa',
        index: 3,
        channelIdentifier: 'c1',
        beginsAt: agora - 600,
        endsAt: agora + 600,
      ),
      LiveTvProgram(title: 'Jornal', channelIdentifier: 'c2', beginsAt: agora - 7200, endsAt: agora - 3600),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// Servidor com uma biblioteca de filmes e a TV ao vivo (no Jellyfin, `CollectionType: livetv`).
class _Servidor extends MediaServerClient {
  static final _sessao = Object();
  final tv = _TvAoVivo();
  final paginas = <String>[];

  @override
  ServerId get serverId => ServerId('casa');

  @override
  MediaBackend get backend => MediaBackend.jellyfin;

  @override
  LiveTvSupport get liveTv => tv;

  @override
  Object get authenticationSessionId => _sessao;

  @override
  Future<List<MediaLibrary>> fetchLibraries() async => [
    MediaLibrary(id: 'tv', backend: backend, title: 'TV ao Vivo', serverId: 'casa', isLiveTv: true),
    MediaLibrary(id: 'filmes', backend: backend, title: 'Filmes', kind: MediaKind.movie, serverId: 'casa'),
  ];

  @override
  Future<LibraryPage<MediaItem>> fetchLibraryPagedContent(
    String libraryId, {
    required LibraryQuery query,
    MediaKind? libraryKind,
    AbortController? abort,
  }) async {
    paginas.add(libraryId);
    return LibraryPage(
      items: [MediaItem(id: '$libraryId-0', backend: backend, kind: MediaKind.movie, title: 'Filme', serverId: 'casa')],
      totalCount: 1,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  testWidgets('a TV ao vivo lista os canais em vez de pedir títulos à biblioteca', (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final servidor = _Servidor();
    final gerente = MultiServerManager()..debugRegisterClientForTesting(servidor);
    final servidores = MultiServerProvider(gerente, DataAggregationService(gerente));
    addTearDown(servidores.dispose);
    addTearDown(gerente.dispose);
    await tester.pumpWidget(ChangeNotifierProvider.value(value: servidores, child: naTela(const LigacaoDoExplorar())));
    await tester.pumpAndSettle();

    final tela = tester.widget<TelaExplorar>(find.byType(TelaExplorar));
    expect(tela.itens.map((item) => item.titulo), ['Canal Um', 'Canal Dois']);
    expect(tela.itens.every((item) => item.aoTocar != null), isTrue);
    expect(servidor.tv.pedidos, 1);
    expect(servidor.paginas, isEmpty, reason: '/Items da TV ao vivo volta vazio: não é pedido');
    expect(tela.itens.map((item) => item.anos), ['Topa ou Não Topa', null], reason: 'o programa no ar sob o nome');
    expect(tela.aoAbrirGuia, isNotNull, reason: 'a TV ao vivo tem a pílula do guia');

    // Trocar para os filmes volta às páginas da biblioteca.
    tela.aoEscolherBiblioteca!('casa:filmes');
    await tester.pumpAndSettle();
    expect(servidor.paginas, ['filmes']);
    final filmes = tester.widget<TelaExplorar>(find.byType(TelaExplorar));
    expect(filmes.itens.map((item) => item.titulo), ['Filme']);
    expect(filmes.aoAbrirGuia, isNull, reason: 'o guia só aparece na TV ao vivo');
  });
}
