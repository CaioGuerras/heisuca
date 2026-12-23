// Ficha da TV (960×540 dp, densidade 2), para comparar com o app da Samsung.
//   HEISUCA_SNAPSHOT=1 flutter test test/visual/tv_titulo_test.dart --update-goldens
// Sem fotos (não há rede no teste): a arte é um degradê das cores do tema.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/design/tema.dart';
import 'package:heisuca/features/inicio/modelo.dart';
import 'package:heisuca/features/titulo/modelo.dart';
import 'package:heisuca/features/titulo/tela_titulo_tv.dart';
import 'package:heisuca/i18n/strings.g.dart';
import 'package:heisuca/utils/platform_detector.dart';

import '../design/componentes/apoio.dart';
import 'heisuca_snapshot.dart';

const _baixo = LogicalKeyboardKey.arrowDown;
const _direita = LogicalKeyboardKey.arrowRight;
const _ok = LogicalKeyboardKey.select;

void main() {
  setUp(() async {
    await LocaleSettings.setLocale(AppLocale.pt);
    TvDetectionService.debugSetTvOverride(true);
  });
  tearDown(() {
    TvDetectionService.debugSetTvOverride(null);
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  for (final (nomeDoTema, tema) in [('glicinia', TemaHeisuca.glicinia), ('oled', TemaHeisuca.oled)]) {
    Widget arte(BuildContext context, Size tamanho) => DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tema.acentoSuave, tema.superficie2],
        ),
      ),
      child: SizedBox.fromSize(size: tamanho),
    );

    PaginaDoTitulo pagina({required bool serie}) => PaginaDoTitulo(
      chave: 'd',
      titulo: serie ? 'Deadwood' : 'Deep Water',
      arte: arte,
      anos: serie ? '2004 – 2006' : '2022',
      generos: 'Drama, Suspense',
      classificacao: '16',
      detalhes: serie ? const ['3 temporadas'] : const ['1 h 56 min'],
      nota: '7,1',
      sinopse:
          'O ex-homem da lei Seth Bullock chega ao acampamento de Deadwood para abrir uma loja de ferragens. O dono '
          'do saloon, Al Swearengen, desconfia dos recém-chegados. Wild Bill Hickok e Calamity Jane também chegam à '
          'cidade, e a lei que ninguém quer passa a ter um rosto.',
      linhaCurta: '1080p · HEVC · 5.1 · Dublado',
      rotuloDeAssistir: serie ? 'Continuar T1:E3' : 'Continuar',
      restam: 'Restam 41 min',
      progresso: 0.6,
      aoAssistir: () {},
      aoDoInicio: () {},
      aoAlternarLista: () {},
      aoAlternarVisto: () {},
      versoes: [
        VersaoDoTitulo(chave: 'a', nome: '4K · HEVC · Dolby Vision', aoEscolher: () {}),
        VersaoDoTitulo(chave: 'b', nome: '1080p · H.264', escolhida: true, aoEscolher: () {}),
      ],
      fichaTecnica: const [
        ('Direção', 'Adrian Lyne'),
        ('Vídeo', '1080p · HEVC · 24 quadros'),
        ('Áudio', 'Português (Brasil) · 5.1, Inglês · 5.1'),
        ('Legendas', 'Português (Brasil), Inglês'),
        ('Tamanho', '8,4 GB'),
      ],
    );

    final temporadas = [
      TemporadaDoTitulo(
        chave: 't1',
        nome: 'Temporada 1',
        episodios: [
          for (final (n, nome) in const [
            'Deadwood',
            'Águas profundas',
            'Reconhecendo o terreno antes da grande tempestade',
            'Aqui jaz um homem',
            'O julgamento de Jack McCall',
            'Praga',
          ].indexed)
            EpisodioDoTitulo(
              chave: 'e$n',
              numero: n + 1,
              nome: nome,
              duracao: '52 min',
              sinopse: 'Bullock e Star montam a loja enquanto Swearengen mede forças com os recém-chegados.',
              progresso: n == 2 ? 0.4 : null,
              visto: n < 2,
              atual: n == 2,
              arte: arte,
              aoTocar: () {},
            ),
        ],
      ),
      const TemporadaDoTitulo(chave: 't2', nome: 'Temporada 2'),
      const TemporadaDoTitulo(chave: 't3', nome: 'Temporada 3'),
    ];

    final elenco = [
      for (final (nome, papel) in const [
        ('Timothy Olyphant', 'Seth Bullock'),
        ('Ian McShane', 'Al Swearengen'),
        ('Molly Parker', 'Alma Garret'),
        ('Brad Dourif', 'Doc Cochran'),
        ('Robin Weigert', 'Calamity Jane'),
        ('John Hawkes', 'Sol Star'),
        ('Paula Malcomson', 'Trixie'),
      ])
        PessoaDoTitulo(chave: nome, nome: nome, papel: papel, aoTocar: () {}),
    ];

    final parecidos = [
      for (final nome in const [
        'Justified',
        'Hell on Wheels',
        'Godless',
        'Yellowstone',
        '1883',
        'Lonesome Dove',
        'Hatfields',
      ])
        ItemDaFileira(chave: nome, titulo: nome, arte: arte, aoTocar: () {}),
    ];

    for (final (nome, serie, teclas) in const [
      ('filme', false, <LogicalKeyboardKey>[]),
      ('filme_botao', false, [_direita, _direita]),
      ('filme_elenco', false, [_baixo]),
      ('serie', true, <LogicalKeyboardKey>[]),
      ('serie_temporada', true, [_baixo]),
      ('serie_episodio', true, [_baixo, _baixo]),
      ('serie_parecidos', true, [_baixo, _baixo, _baixo, _baixo]),
      ('detalhes', false, [_direita, _direita, _direita, _direita, _ok]),
    ]) {
      testWidgets('Ficha da TV: $nomeDoTema, $nome', (tester) async {
        await heisucaLoadFonts();
        tester.view.physicalSize = const Size(1920, 1080);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          naTela(
            tema: tema,
            TelaTituloTv(
              pagina: pagina(serie: serie),
              temporadas: serie ? temporadas : null,
              elenco: elenco,
              parecidos: parecidos,
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final tecla in teclas) {
          await tester.sendKeyEvent(tecla);
          await tester.pumpAndSettle();
        }
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/tv_titulo_${nomeDoTema}_$nome.png'));
      }, skip: !heisucaSnapshotEnabled);
    }
  }
}
