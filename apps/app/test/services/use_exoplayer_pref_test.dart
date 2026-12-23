import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/services/settings_service.dart';

import '../test_helpers/prefs.dart';

// Heisuca, 30/11/2026: na Android TV o player do Android (ExoPlayer) passa a ser o padrão, porque o mpv com
// mediacodec deixava a tela preta e o software não aguenta em TV fraca (MT9221). A chave é nova para que o
// "false" antigo, salvo só por ser o padrão de antes, não prenda a TV no mpv.
void main() {
  tearDown(() => UseExoPlayerPref.debugAndroidTvOverride = null);

  Future<SettingsService> settingsWith(Map<String, Object> values) async {
    resetSharedPreferencesForTest(initialAsync: values);
    SettingsService.resetForTesting();
    return SettingsService.getInstance();
  }

  test('Android TV sem nada salvo usa o player do Android', () async {
    UseExoPlayerPref.debugAndroidTvOverride = true;
    final settings = await settingsWith({});
    expect(settings.read(SettingsService.useExoPlayer), isTrue);
  });

  test('Android TV ignora o false antigo', () async {
    UseExoPlayerPref.debugAndroidTvOverride = true;
    final settings = await settingsWith({UseExoPlayerPref.legacyKey: false});
    expect(settings.read(SettingsService.useExoPlayer), isTrue);
  });

  test('escolha nova (mpv) na TV é respeitada e persiste', () async {
    UseExoPlayerPref.debugAndroidTvOverride = true;
    final settings = await settingsWith({});
    await settings.write(SettingsService.useExoPlayer, false);
    expect(settings.read(SettingsService.useExoPlayer), isFalse);
    expect(settings.read(SettingsService.useExoPlayer), isFalse);
  });

  test('fora da TV o padrão continua mpv', () async {
    UseExoPlayerPref.debugAndroidTvOverride = false;
    final settings = await settingsWith({});
    expect(settings.read(SettingsService.useExoPlayer), isFalse);
  });

  test('fora da TV a escolha antiga é conservada', () async {
    UseExoPlayerPref.debugAndroidTvOverride = false;
    final settings = await settingsWith({UseExoPlayerPref.legacyKey: true});
    expect(settings.read(SettingsService.useExoPlayer), isTrue);
  });
}
