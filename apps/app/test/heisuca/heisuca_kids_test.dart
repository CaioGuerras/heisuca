import 'package:heisuca/heisuca/theme/temas/tema_ichigo.dart';
import 'package:heisuca/heisuca/theme/temas/tema_sorairo.dart';
import 'package:heisuca/heisuca/theme/temas/tema_hisui.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:heisuca/cgflix/cgflix_theme.dart';
import 'package:heisuca/heisuca/heisuca_profile_screen.dart';
import 'package:heisuca/heisuca/kids/heisuca_kids.dart';
import 'package:heisuca/heisuca/kids/heisuca_kids_flow.dart';
import 'package:heisuca/heisuca/kids/heisuca_kids_identity.dart';
import 'package:heisuca/heisuca/kids/heisuca_kids_photo.dart';
import 'package:heisuca/heisuca/kids/heisuca_kids_opening.dart';
import 'package:heisuca/profiles/active_profile_provider.dart';
import 'package:heisuca/profiles/profile.dart';
import 'package:heisuca/connection/connection.dart';
import 'package:heisuca/services/jellyfin_client.dart';
import 'package:heisuca/i18n/strings.g.dart';
import '../test_helpers/prefs.dart';
import '../visual/heisuca_snapshot.dart';

class _Profiles extends ChangeNotifier implements ActiveProfileProvider {
  _Profiles(this._active);
  final Profile _active;
  @override
  Profile? get active => _active;
  @override
  String? get activeId => _active.id;
  @override
  List<Profile> get profiles => [_active];
  @override
  String? avatarUrlFor(String profileId) => null;
  @override
  bool get isBinding => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Responsável ativo com a criança salva no aparelho (para editar e excluir).
class _Family extends _Profiles {
  _Family() : super(_parent);
  @override
  List<Profile> get profiles => [_parent, _child];
}

final _now = DateTime(2026, 10, 23);
final _parent = Profile.local(id: 'pai', displayName: 'Caio', createdAt: _now);
final _child = Profile.local(id: 'kids-1', displayName: 'Ana', createdAt: _now);
final _record = HeisucaKidsRecord(
  parentProfileId: 'pai',
  kidsProfileId: 'kids-1',
  variant: CgflixThemeVariant.ichigo,
  ceiling: 'livre',
  pinHash: computePinHash('2468'),
  name: 'Ana',
);

Future<void> _pumpYou(WidgetTester tester, Profile active, {CgflixThemeVariant theme = CgflixThemeVariant.isis}) async {
  tester.view.physicalSize = const Size(412, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final profiles = _Profiles(active);
  addTearDown(profiles.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ActiveProfileProvider>.value(value: profiles),
        ChangeNotifierProvider<HeisucaKids>.value(value: HeisucaKids.instance),
      ],
      child: MaterialApp(theme: cgflixAppTheme(theme), home: const HeisucaProfileScreen()),
    ),
  );
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    resetSharedPreferencesForTest();
    HeisucaKids.instance.debugReset();
  });

  group('registro do modo infantil', () {
    test('grava, relê e acha pelo responsável e pelo perfil infantil', () async {
      await HeisucaKids.instance.save(_record);
      HeisucaKids.instance.debugReset();
      await HeisucaKids.instance.load();
      final r = HeisucaKids.instance.forParent('pai')!;
      expect(r.kidsProfileId, 'kids-1');
      expect(HeisucaKids.instance.isKids('kids-1'), isTrue);
      expect(HeisucaKids.instance.isKids('pai'), isFalse);
      expect(HeisucaKids.instance.variantFor('kids-1'), CgflixThemeVariant.ichigo);
      expect(verifyPin('2468', r.pinHash), isTrue);
      expect(verifyPin('0000', r.pinHash), isFalse);
      final raw = (await SharedPreferences.getInstance()).getString('heisuca.kids.v1')!;
      expect(raw, isNot(contains('2468')), reason: 'o PIN nunca é gravado em texto');
    });
    test('registro corrompido não trava a abertura e tema adulto não vira kids', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('heisuca.kids.v1', '{quebrado');
      await HeisucaKids.instance.load();
      expect(HeisucaKids.instance.loaded, isTrue);
      await prefs.setString('heisuca.kids.v1', '[{"pai":"p","kids":"k","tema":"isis","pin":"x"}]');
      await HeisucaKids.instance.load();
      expect(HeisucaKids.instance.isKids('k'), isFalse);
    });
  });

  test('temas Ichigo e Sorairo com as cores oficiais, claros e fora do seletor', () {
    expect(CgflixPalette.ichigo.accent, TemaIchigo.temaCorAcento);
    expect(CgflixPalette.ichigo.background, TemaHisui.temaCorFundo);
    expect(CgflixPalette.sorairo.accent, TemaSorairo.temaCorAcento);
    expect(CgflixPalette.sorairo.isLight, isTrue);
    expect(cgflixAppTheme(CgflixThemeVariant.ichigo).extension<CgflixPalette>()?.variant, CgflixThemeVariant.ichigo);
    expect(cgflixAppTheme(CgflixThemeVariant.sorairo).colorScheme.primary, TemaSorairo.temaCorAcento);
    expect(
      [
        for (final v in CgflixThemeVariant.doCelular)
          if (!v.isKids) v,
      ],
      [CgflixThemeVariant.isis, CgflixThemeVariant.heitor, CgflixThemeVariant.sumi],
    );
  });

  for (final variant in [CgflixThemeVariant.ichigo, CgflixThemeVariant.sorairo]) {
    testWidgets('criação ${variant.name}: campo tem contraste antes do toque', (tester) async {
      tester.view.physicalSize = const Size(412, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(theme: cgflixAppTheme(CgflixThemeVariant.isis), home: const HeisucaKidsSetupScreen()),
      );
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(variant == CgflixThemeVariant.ichigo ? 'Menina · Ichigo' : 'Menino · Sorairo'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      final theme = Theme.of(tester.element(field));
      final background = CgflixPalette.of(tester.element(field)).background;
      final label = theme.inputDecorationTheme.labelStyle?.color ?? theme.colorScheme.onSurfaceVariant;
      final ratio = (label.computeLuminance() + .05) / (background.computeLuminance() + .05);
      expect(ratio < 1 ? 1 / ratio : ratio, greaterThanOrEqualTo(4.5));
      expect(theme.brightness, Brightness.dark); // F2: herda o tema do app (Shikkoku) na configuração
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('foto local aparece na criação, na edição e na abertura', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      tester.view.physicalSize = const Size(412, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final dir = Directory.systemTemp.createTempSync('heisuca-kids-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/foto.png')
        ..writeAsBytesSync(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAAAGUlEQVR4nGO8I2fEQApgIkn1qIZRDUNKAwDJTwFMq+x9qAAAAABJRU5ErkJggg==',
          ),
        );
      final uri = file.uri.toString();
      Future<void> checkPhoto() async {
        for (var attempt = 0; attempt < 10; attempt++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump();
          if (find.byType(RawImage).evaluate().isNotEmpty &&
              tester.widget<RawImage>(find.byType(RawImage).first).image != null) {
            break;
          }
        }
        expect(find.byType(ClipOval), findsOneWidget);
        final image = tester.widget<Image>(find.byType(Image).first);
        final resized = image.image as ResizeImage;
        expect((resized.imageProvider as FileImage).file.uri.toString(), uri);
        expect(tester.widget<RawImage>(find.byType(RawImage).first).image, isNotNull);
        expect(image.fit, BoxFit.cover);
        expect(find.bySemanticsLabel(RegExp('Foto da criança')), findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: cgflixAppTheme(),
          home: HeisucaKidsSetupScreen(pickPhoto: () async => uri),
        ),
      );
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Escolher foto'));
        await tester.pump();
      });
      await checkPhoto();
      final profiles = _Profiles(_child.copyWith(avatarThumbUrl: uri));
      addTearDown(profiles.dispose);
      await tester.runAsync(
        () => tester.pumpWidget(
          ChangeNotifierProvider<ActiveProfileProvider>.value(
            value: profiles,
            child: MaterialApp(
              theme: cgflixAppTheme(CgflixThemeVariant.ichigo),
              home: HeisucaKidsIdentityScreen(record: _record, pickPhoto: () async => uri),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await checkPhoto();
      await tester.runAsync(
        () => tester.pumpWidget(
          MaterialApp(
            home: HeisucaKidsOpening(variant: CgflixThemeVariant.ichigo, name: 'Ana', photo: uri),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await checkPhoto();
      await tester.pumpWidget(const SizedBox());
      imageCache.clear();
      imageCache.clearLiveImages();
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('foto ausente, inválida ou remota conserva a assinatura sem abrir rede', (tester) async {
    for (final uri in [null, 'https://exemplo.invalid/foto.jpg', 'não é arquivo']) {
      await tester.pumpWidget(
        MaterialApp(
          home: HeisucaKidsPhoto(uri: uri, size: 96, fallback: const Text('Assinatura infantil')),
        ),
      );
      expect(find.text('Assinatura infantil'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    }
  });

  test('mensagens da ativação no servidor em português', () {
    expect(const CgflixKidsException(404).message, contains('não oferece'));
    expect(const CgflixKidsException(429).message, contains('Muitas tentativas'));
  });

  testWidgets('responsável vê a entrada do modo infantil', (tester) async {
    await HeisucaKids.instance.load();
    await _pumpYou(tester, _parent);
    expect(find.text('Modo infantil'), findsOneWidget);
    expect(find.text('Trocar perfil'), findsOneWidget);
    expect(find.textContaining('144'), findsNothing, reason: 'não anunciar 144 Hz sem verificar');
    expect(tester.takeException(), isNull);
  });

  testWidgets('kids configurado: a linha entra, o botão à direita abre a edição', (tester) async {
    await HeisucaKids.instance.save(_record);
    await _pumpYou(tester, _parent);
    expect(find.text('Entrar no perfil Ana'), findsOneWidget);
    expect(find.text('Perfil infantil'), findsNothing, reason: 'uma linha só, sem item duplicado');
    await tester.tap(find.byTooltip('Editar perfil de Ana'));
    await tester.pumpAndSettle();
    expect(find.byType(HeisucaKidsIdentityScreen), findsOneWidget);
    expect(find.text('Excluir perfil infantil'), findsOneWidget);
  });

  Future<List<String>> excluir(WidgetTester tester, String pin) async {
    tester.view.physicalSize = const Size(412, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await HeisucaKids.instance.save(_record);
    final apagados = <String>[];
    final profiles = _Family();
    addTearDown(profiles.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: ChangeNotifierProvider<ActiveProfileProvider>.value(
          value: profiles,
          child: MaterialApp(
            theme: cgflixAppTheme(),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => HeisucaKidsIdentityScreen(
                        record: _record,
                        deleteProfile: (_, p) async {
                          apagados.add(p.id);
                          return true;
                        },
                      ),
                    ),
                  ),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Excluir perfil infantil'));
    await tester.tap(find.text('Excluir perfil infantil'));
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)), pin);
    await tester.pumpAndSettle();
    return apagados;
  }

  testWidgets('excluir com PIN errado não apaga nada', (tester) async {
    expect(await excluir(tester, '0000'), isEmpty);
    expect(HeisucaKids.instance.forParent('pai'), isNotNull);
    expect(find.text('PIN incorreto.'), findsOneWidget);
  });

  testWidgets('excluir com o PIN do responsável apaga o perfil e o registro do kids', (tester) async {
    expect(await excluir(tester, '2468'), ['kids-1']);
    expect(HeisucaKids.instance.forParent('pai'), isNull);
    expect(find.byType(HeisucaKidsIdentityScreen), findsNothing);
  });

  testWidgets('modo infantil: só Favoritos, Bibliotecas e a saída com PIN', (tester) async {
    await HeisucaKids.instance.save(_record);
    await _pumpYou(tester, _child, theme: CgflixThemeVariant.ichigo);
    expect(find.text('Sair do modo infantil'), findsOneWidget);
    for (final hidden in [
      'Trocar perfil',
      'Sair da conta',
      'Fonte atual',
      'Baixados',
      'Configurações Heisuca',
      'Sobre o Heisuca',
    ]) {
      expect(find.text(hidden), findsNothing, reason: '$hidden não pode aparecer para a criança');
    }
    expect(find.text('Favoritos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final variant in [CgflixThemeVariant.ichigo, CgflixThemeVariant.sorairo]) {
    testWidgets('abertura kids ${variant.name} monta e termina', (tester) async {
      var done = false;
      tester.view.physicalSize = const Size(412, 914);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: HeisucaKidsOpening(variant: variant, name: 'Ana', onFinished: () => done = true),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1400));
      expect(find.text('Oi, Ana!'), findsOneWidget);
      expect(find.text('Vamos assistir?'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1700));
      expect(done, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('captura da abertura kids (HEISUCA_SNAPSHOT=1)', skip: !heisucaSnapshotEnabled, (tester) async {
    await heisucaLoadFonts();
    await tester.runAsync(() async {
      final loader = FontLoader('Fredoka')..addFont(rootBundle.load('assets/fonts/Fredoka-VF.ttf'));
      await loader.load();
    });
    heisucaPhoneView(tester);
    for (final variant in [CgflixThemeVariant.ichigo, CgflixThemeVariant.sorairo]) {
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: HeisucaKidsOpening(key: ValueKey(variant), variant: variant, name: 'Ana'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1800));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
      await expectLater(find.byType(HeisucaKidsOpening), matchesGoldenFile('../visual/out/kids_${variant.name}.png'));
    }
    await tester.pumpWidget(const SizedBox());
  });

  test('conexão do usuário infantil do servidor é reconhecida (não é emprestada nem ligada a adulto)', () {
    JellyfinConnection conn(String user) => JellyfinConnection(
      id: 'm/$user',
      baseUrl: 'https://servidor.exemplo',
      serverName: 'CGFLIX',
      serverMachineId: 'm',
      userId: user,
      userName: user,
      accessToken: 't',
      deviceId: 'd',
      createdAt: DateTime(2026),
    );
    expect(heisucaIsKidsConnection(conn('caioguerras-kids')), isTrue);
    expect(heisucaIsKidsConnection(conn('caioguerras')), isFalse);
    expect(heisucaIsKidsConnection(conn('kidsfan')), isFalse);
  });
}
