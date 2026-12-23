import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/media/media_item.dart';
import 'package:heisuca/media/media_kind.dart';
import 'package:heisuca/media/media_source_info.dart';
import 'package:heisuca/mpv/mpv.dart';
import 'package:heisuca/services/settings_service.dart';
import 'package:heisuca/services/subtitle_preference.dart';
import 'package:heisuca/services/track_selection_service.dart';

import '../test_helpers/prefs.dart';

/// Linha "Legenda" dos Ajustes da TV. Até a 3040, "Legenda padrão: Desligada" gravava só o idioma da busca de
/// legendas: a legenda do servidor continuava entrando.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final dublado = AudioTrack(id: '1', language: 'por', isDefault: true);
  final ingles = SubtitleTrack(id: '1', language: 'eng', isDefault: true);
  final portugues = SubtitleTrack(id: '2', language: 'por');
  final forcada = SubtitleTrack(id: '3', language: 'por', isForced: true);
  final forcadaDeFora = SubtitleTrack(id: '4', language: 'jpn', isForced: true);
  final todas = [ingles, forcadaDeFora, forcada, portugues];

  late SettingsService ajustes;

  setUp(() async {
    resetSharedPreferencesForTest();
    ajustes = await SettingsService.getInstance();
  });

  TrackSelectionService seletor({List<MediaSubtitleTrack> catalogo = const [], int? padrao}) => TrackSelectionService(
    metadata: MediaItem.jellyfin(id: 'filme', kind: MediaKind.movie, title: 'Teste'),
    plexMediaInfo: catalogo.isEmpty
        ? null
        : MediaSourceInfo(
            videoUrl: '',
            audioTracks: const [],
            subtitleTracks: catalogo,
            chapters: const [],
            defaultSubtitleStreamIndex: padrao,
          ),
  );

  MediaSubtitleTrack linha(int id, String idioma, {bool forcada = false}) =>
      MediaSubtitleTrack(id: id, index: id, language: idioma, languageCode: idioma, selected: false, forced: forcada);

  test('"Automática" é o padrão e não muda a escolha do servidor', () async {
    expect(ajustes.read(SettingsService.heisucaTvLegenda), LegendaDaTv.automatica);
    expect(seletor().selectSubtitleTrack(todas, null, dublado)!.track, ingles);
  });

  test('"Sempre em português" liga a legenda completa mesmo com áudio dublado', () async {
    await ajustes.write(SettingsService.heisucaTvLegenda, LegendaDaTv.portugues);
    expect(seletor().selectSubtitleTrack(todas, null, dublado)!.track, portugues);
  });

  test('"Sempre em português" vence a legenda desligada pelo servidor', () async {
    await ajustes.write(SettingsService.heisucaTvLegenda, LegendaDaTv.portugues);
    final servico = seletor(catalogo: [linha(2, 'por')], padrao: -1);
    expect(servico.selectSubtitleTrack([portugues], null, dublado)!.track, portugues);
  });

  test('"Sempre em português" sem faixa em português segue o servidor', () async {
    await ajustes.write(SettingsService.heisucaTvLegenda, LegendaDaTv.portugues);
    expect(seletor().selectSubtitleTrack([ingles, forcadaDeFora], null, dublado)!.track, ingles);
  });

  test('"Sempre em português" espera a faixa que o arquivo anuncia e o player ainda não entregou', () async {
    await ajustes.write(SettingsService.heisucaTvLegenda, LegendaDaTv.portugues);
    final servico = seletor(catalogo: [linha(1, 'eng'), linha(2, 'por')], padrao: 1);
    expect(servico.selectSubtitleTrack(const [], null, dublado), isNull);
  });

  test('"Só as forçadas" troca a legenda do servidor pela forçada em português', () async {
    await ajustes.write(SettingsService.heisucaTvLegenda, LegendaDaTv.soForcadas);
    expect(seletor().selectSubtitleTrack(todas, null, dublado)!.track, forcada);
  });

  test('"Só as forçadas" sem forçada em português deixa a legenda desligada', () async {
    await ajustes.write(SettingsService.heisucaTvLegenda, LegendaDaTv.soForcadas);
    expect(seletor().selectSubtitleTrack([ingles, forcadaDeFora, portugues], null, dublado)!.track, SubtitleTrack.off);
  });

  test('a escolha feita no player vence os Ajustes', () async {
    await ajustes.write(SettingsService.heisucaTvLegenda, LegendaDaTv.soForcadas);
    expect(seletor().selectSubtitleTrack(todas, SubtitlePreference.track(ingles), dublado)!.track, ingles);
    await ajustes.write(SettingsService.heisucaTvLegenda, LegendaDaTv.portugues);
    expect(seletor().selectSubtitleTrack(todas, const SubtitlePreference.off(), dublado)!.track, SubtitleTrack.off);
  });
}
