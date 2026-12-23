import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/design/tema.dart';
import 'package:heisuca/features/titulo/ligacao.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/media/ids.dart';
import 'package:heisuca/media/media_backend.dart';
import 'package:heisuca/media/media_file_info.dart';
import 'package:heisuca/media/media_item.dart';
import 'package:heisuca/media/media_kind.dart';
import 'package:heisuca/media/media_server_client.dart';
import 'package:heisuca/media/media_version.dart';
import 'package:heisuca/services/settings_service.dart';
import 'package:heisuca/utils/video_player_navigation.dart';

import '../../design/componentes/apoio.dart';
import '../../test_helpers/prefs.dart';

const _versoes = [
  MediaVersion(id: 'v1080', width: 1920, height: 1080, videoResolution: '1080', videoCodec: 'h264'),
  MediaVersion(id: 'v4k', width: 3840, height: 2160, videoResolution: '4k', videoCodec: 'hevc'),
];

MediaFileVersion _arquivo(String id, int largura, int altura, String idioma) => MediaFileVersion(
  id: id,
  parts: [
    MediaFilePart(
      streams: [
        MediaStreamDetails(kind: MediaStreamKind.video, ordinal: 1, width: largura, height: altura, codec: 'hevc'),
        MediaStreamDetails(kind: MediaStreamKind.audio, ordinal: 2, languageCode: idioma, channels: 6),
      ],
    ),
  ],
);

final _info = MediaFileInfo(versions: [_arquivo('v1080', 1920, 1080, 'por'), _arquivo('v4k', 3840, 2160, 'eng')]);

MediaItem _filme({int? visto, List<MediaVersion>? versoes}) => PlexMediaItem(
  id: 'filme',
  kind: MediaKind.movie,
  title: 'A Viagem',
  durationMs: 100 * 60000,
  viewOffsetMs: visto,
  genres: const ['Aventura', 'Drama', 'Família'],
  mediaVersions: versoes,
  serverId: 'casa',
);

MediaItem _episodio(int numero, {bool visto = false}) => PlexMediaItem(
  id: 'e$numero',
  kind: MediaKind.episode,
  title: 'Capítulo $numero',
  summary: 'O que acontece no capítulo $numero.',
  index: numero,
  parentId: 't1',
  parentIndex: 1,
  grandparentId: 'serie',
  grandparentTitle: 'Frieren',
  durationMs: 24 * 60000,
  viewCount: visto ? 1 : 0,
  serverId: 'casa',
);

final _serie = PlexMediaItem(id: 'serie', kind: MediaKind.show, title: 'Frieren', serverId: 'casa');
final _temporada = PlexMediaItem(id: 't1', kind: MediaKind.season, index: 1, parentId: 'serie', serverId: 'casa');

class _Servidor extends MediaServerClient {
  _Servidor(this.itens, {this.filhos = const {}});

  final Map<String, MediaItem> itens;
  final Map<String, List<MediaItem>> filhos;
  final pedidosDeInfo = <String>[];

  @override
  ServerId get serverId => ServerId('casa');

  @override
  MediaBackend get backend => MediaBackend.plex;

  @override
  Future<MediaItem?> fetchItem(String id) async => itens[id];

  @override
  Future<({MediaItem? item, MediaItem? onDeckEpisode})> fetchItemWithOnDeck(
    String id, {
    void Function(MediaItem)? onItemReady,
  }) async => (item: itens[id], onDeckEpisode: null);

  @override
  Future<List<MediaItem>> fetchChildren(String parentId) async => filhos[parentId] ?? const [];

  @override
  Future<MediaFileInfo?> getFileInfo(MediaItem item) async {
    pedidosDeInfo.add(item.id);
    return _info;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Future<void> _abrir(WidgetTester tester, MediaItem item, _Servidor servidor) async {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    naTela(
      tema: TemaHeisuca.glicinia,
      LigacaoDoTitulo(naTv: true, item: item, clienteDe: (_, _) => servidor),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tecla(WidgetTester tester, LogicalKeyboardKey tecla) async {
  await tester.sendKeyEvent(tecla);
  await tester.pumpAndSettle();
}

Future<void> _abrirDetalhes(WidgetTester tester) async {
  final botao = find.byKey(const Key('heisuca-tv-title-detalhes'));
  for (
    var i = 0;
    i < 5 && !Focus.of(tester.element(find.descendant(of: botao, matching: find.byType(Icon)))).hasFocus;
    i++
  ) {
    await _tecla(tester, LogicalKeyboardKey.arrowRight);
  }
  await _tecla(tester, LogicalKeyboardKey.enter);
}

const _doInicio = Key('heisuca-tv-title-inicio');

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    await SettingsService.getInstance();
    await LocaleSettings.setLocale(AppLocale.pt);
  });
  tearDown(() => LocaleSettings.setLocaleSync(AppLocale.en));

  testWidgets('parado no meio: "Do início" aparece e a linha diz quanto falta', (tester) async {
    final filme = _filme(visto: 40 * 60000);
    await _abrir(tester, filme, _Servidor({'filme': filme}));
    expect(find.byKey(_doInicio), findsOneWidget);
    expect(find.text('Restam 1 h'), findsOneWidget);
  });

  testWidgets('do começo: sem "Do início", a linha descreve o arquivo e os gêneros são dois', (tester) async {
    final filme = _filme();
    await _abrir(tester, filme, _Servidor({'filme': filme}));
    expect(find.byKey(_doInicio), findsNothing);
    expect(find.text('5.1 · Dublado'), findsOneWidget);
    expect(find.textContaining('Aventura, Drama'), findsOneWidget);
    expect(find.textContaining('Família'), findsNothing);
  });

  testWidgets('trocar a versão muda a linha do arquivo e fica guardada', (tester) async {
    final filme = _filme(versoes: _versoes);
    final servidor = _Servidor({'filme': filme});
    await saveMediaVersionPreferenceFor(filme, index: 0, versions: _versoes);
    await _abrir(tester, filme, servidor);
    expect(find.text('5.1 · Dublado'), findsOneWidget);

    await _abrirDetalhes(tester);
    final quatroK = find.byKey(const Key('heisuca-tv-title-versao-v4k'));
    expect(quatroK, findsOneWidget);
    expect(find.byKey(const Key('heisuca-tv-title-versao-v1080')), findsOneWidget);
    await _tecla(tester, LogicalKeyboardKey.arrowDown);
    await _tecla(tester, LogicalKeyboardKey.enter);

    expect(quatroK, findsNothing);
    expect(find.text('4K · 5.1'), findsOneWidget);
    expect((await resolveSavedMediaVersionFor(filme))?.index, 1);
  });

  testWidgets('uma versão só: Detalhes não oferece escolha', (tester) async {
    final filme = _filme(versoes: [_versoes.first]);
    await _abrir(tester, filme, _Servidor({'filme': filme}));
    await _abrirDetalhes(tester);
    expect(find.text('Português 5.1'), findsOneWidget);
    expect(find.byKey(const Key('heisuca-tv-title-versao-v1080')), findsNothing);
  });

  group('série sem episódio em andamento', () {
    _Servidor servidor() => _Servidor(
      {'serie': _serie},
      filhos: {
        'serie': [_temporada],
        't1': [_episodio(1, visto: true), _episodio(2)],
      },
    );

    testWidgets('a linha do arquivo é a do episódio que o botão vai tocar', (tester) async {
      final casa = servidor();
      await _abrir(tester, _serie, casa);
      expect(casa.pedidosDeInfo, ['e2']);
      expect(find.text('5.1 · Dublado'), findsOneWidget);
    });

    testWidgets('com os spoilers escondidos, só a sinopse do episódio já visto aparece', (tester) async {
      final ajustes = await SettingsService.getInstance();
      await ajustes.write(SettingsService.hideSpoilers, true);
      await _abrir(tester, _serie, servidor());
      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      expect(find.textContaining('no capítulo 2'), findsNothing);
      await _tecla(tester, LogicalKeyboardKey.arrowLeft);
      expect(find.textContaining('no capítulo 1'), findsOneWidget);
    });
  });
}
