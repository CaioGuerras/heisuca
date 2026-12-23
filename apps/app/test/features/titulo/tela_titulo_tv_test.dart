import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heisuca/design/tema.dart';
import 'package:heisuca/features/inicio/modelo.dart' show ItemDaFileira;
import 'package:heisuca/features/titulo/modelo.dart';
import 'package:heisuca/features/titulo/tela_titulo_tv.dart';

import '../../design/componentes/apoio.dart';

/// Uma TV de 1080p: 960×540 dp com densidade 2.
void _naTv(WidgetTester tester) {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

Widget _tela(TelaTituloTv tela, {double letra = 1}) => naTela(
  tema: TemaHeisuca.glicinia,
  Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(letra)),
      child: tela,
    ),
  ),
);

const _botaoDeTocar = Key('heisuca-tv-title-play');
const _botaoDoInicio = Key('heisuca-tv-title-inicio');
const _botaoDaLista = Key('heisuca-tv-title-lista');
const _botaoVisto = Key('heisuca-tv-title-visto');
const _botaoDetalhes = Key('heisuca-tv-title-detalhes');

const _elenco = [
  PessoaDoTitulo(chave: 'p1', nome: 'Ana Prado', papel: 'Lívia'),
  PessoaDoTitulo(chave: 'p2', nome: 'Beto Sá', papel: 'Nando'),
];

PaginaDoTitulo _filme({
  String? sinopse = 'Dois amigos encontram uma aventura.',
  VoidCallback? aoAssistir,
  VoidCallback? aoDoInicio,
  String? restam,
  double? progresso,
  List<VersaoDoTitulo> versoes = const [],
  List<(String, String)> fichaTecnica = const [('Direção', 'Maria Silva'), ('Tamanho', 'Não informado')],
}) => PaginaDoTitulo(
  chave: 'filme',
  titulo: 'Uma aventura',
  nota: '7,1',
  anos: '2011',
  generos: 'Comédia, Ficção científica',
  detalhes: const ['1h 44min'],
  classificacao: '12',
  sinopse: sinopse,
  linhaCurta: '5.1 · Dublado',
  aoAssistir: aoAssistir ?? () {},
  aoAlternarLista: () {},
  aoAlternarVisto: () {},
  aoDoInicio: aoDoInicio,
  restam: restam,
  progresso: progresso,
  versoes: versoes,
  fichaTecnica: fichaTecnica,
);

TemporadaDoTitulo _temporada({void Function(int)? aoTocar}) => TemporadaDoTitulo(
  chave: 't1',
  nome: 'Temporada 1',
  episodios: [
    for (var n = 1; n <= 6; n++)
      EpisodioDoTitulo(
        chave: 'e$n',
        numero: n,
        nome: 'Nome $n',
        duracao: '24 min',
        sinopse: 'O que acontece no episódio $n.',
        visto: n == 1,
        atual: n == 2,
        progresso: n == 2 ? .4 : null,
        aoTocar: () => aoTocar?.call(n),
      ),
  ],
);

Future<void> _tecla(WidgetTester tester, LogicalKeyboardKey tecla) async {
  await tester.sendKeyEvent(tecla);
  await tester.pumpAndSettle();
}

/// O botão (ou cartão) de chave [chave] está com o foco?
bool _emFoco(WidgetTester tester, Key chave) {
  final foco = FocusManager.instance.primaryFocus?.context;
  if (foco == null) return false;
  var achou = foco.widget.key == chave;
  foco.visitAncestorElements((pai) {
    achou = achou || pai.widget.key == chave;
    return !achou;
  });
  return achou;
}

void main() {
  for (final letra in [1.0, 2.0]) {
    testWidgets('TV 960×540, letra $letra: sinopse ocupa três linhas e termina em palavra inteira', (tester) async {
      _naTv(tester);
      final texto = List.filled(
        30,
        'Dois amigos vão. Eles vêm. Todos vão. Ela vem. Ele vai. Nós vamos. Eles vão.',
      ).join(' ');
      var assistiu = false;
      await tester.pumpWidget(
        _tela(
          letra: letra,
          TelaTituloTv(
            pagina: _filme(sinopse: texto, aoAssistir: () => assistiu = true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final textos = tester.widgetList<Text>(find.byType(Text));
      final sinopse = textos.singleWhere((t) => t.data?.startsWith('Dois amigos') ?? false);
      expect(sinopse.maxLines, 3);
      final visivel = sinopse.data!;
      expect(visivel.endsWith('…'), isTrue);
      final inteiro = visivel.substring(0, visivel.length - 1);
      expect(texto.startsWith(inteiro), isTrue);
      expect(
        texto.substring(inteiro.length),
        matches(RegExp(r'^[.,]? ')),
        reason: 'o corte vem no fim de uma palavra, nunca no meio dela',
      );
      expect(inteiro, isNot(endsWith('.')), reason: 'nada de ponto seguido de reticências');
      // O texto como foi desenhado, com o estilo que ele herda da tela, e não uma medição à parte.
      final desenhado = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.byWidget(sinopse), matching: find.byType(RichText)),
      );
      expect(desenhado.didExceedMaxLines, isFalse, reason: 'as reticências ficam à vista');
      final altura = desenhado.textScaler.scale(sinopse.style!.fontSize!) * sinopse.style!.height!;
      expect(desenhado.size.height, closeTo(altura * 3, 3));
      expect(find.bySemanticsLabel(texto), findsOneWidget, reason: 'a acessibilidade conserva a sinopse completa');
      await _tecla(tester, LogicalKeyboardKey.select);
      expect(assistiu, isTrue, reason: 'Assistir permanece acessível pelo D-pad com a sinopse maior');
      final botao = tester.getRect(find.byKey(_botaoDeTocar));
      expect(botao.top, greaterThanOrEqualTo(0));
      expect(botao.bottom, lessThanOrEqualTo(540));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('os botões vêm na ordem da Samsung e os dados do arquivo ficam acima deles', (tester) async {
    _naTv(tester);
    await tester.pumpWidget(
      _tela(
        TelaTituloTv(
          pagina: _filme(aoDoInicio: () {}, restam: 'Restam 12 min', progresso: .8),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final botoes = [_botaoDeTocar, _botaoDoInicio, _botaoDaLista, _botaoVisto, _botaoDetalhes];
    final esquerdas = [for (final b in botoes) tester.getTopLeft(find.byKey(b)).dx];
    expect(esquerdas, [...esquerdas]..sort());
    expect(find.text('Restam 12 min'), findsOneWidget);
    expect(find.text('5.1 · Dublado'), findsNothing, reason: 'quanto falta vale mais do que o formato do arquivo');
    expect(
      tester.getBottomLeft(find.text('Restam 12 min')).dy,
      lessThan(tester.getTopLeft(find.byKey(_botaoDeTocar)).dy),
    );

    for (final botao in botoes) {
      expect(_emFoco(tester, botao), isTrue, reason: '$botao');
      await _tecla(tester, LogicalKeyboardKey.arrowRight);
    }
  });

  testWidgets('sem posição salva não há "Do início" e a linha mostra o arquivo', (tester) async {
    _naTv(tester);
    await tester.pumpWidget(_tela(TelaTituloTv(pagina: _filme())));
    await tester.pumpAndSettle();
    expect(find.byKey(_botaoDoInicio), findsNothing);
    expect(find.text('5.1 · Dublado'), findsOneWidget);
  });

  testWidgets('filme: o Elenco já aparece na primeira tela e sobe ao receber o foco', (tester) async {
    _naTv(tester);
    await tester.pumpWidget(
      _tela(
        TelaTituloTv(
          pagina: _filme(),
          elenco: _elenco,
          parecidos: const [ItemDaFileira(chave: 'x', titulo: 'Outro filme')],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Elenco')).bottom, lessThan(540 - 13), reason: 'à vista, dentro da área segura');
    expect(
      tester.getTopLeft(find.text('Mais como este')).dy - tester.getTopLeft(find.text('Elenco')).dy,
      closeTo(199, 1),
      reason: 'o elenco vem antes e os dois dividem a tela: 72 e 470 px, como na Samsung',
    );

    await _tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(tester.getTopLeft(find.text('Elenco')).dy, closeTo(36, 1), reason: '72 px do alto na tela de 1080');
    await _tecla(tester, LogicalKeyboardKey.arrowUp);
    expect(_emFoco(tester, _botaoDeTocar), isTrue);
    expect(tester.getRect(find.text('Elenco')).top, greaterThan(400), reason: 'voltar aos botões mostra a cabeça');
  });

  testWidgets('com o foco nos botões, do segundo plano só se vê o título', (tester) async {
    _naTv(tester);
    await tester.pumpWidget(_tela(TelaTituloTv(pagina: _filme(), elenco: _elenco)));
    await tester.pumpAndSettle();
    double opacidade(String texto) => tester
        .widgetList<FadeTransition>(find.ancestor(of: find.text(texto), matching: find.byType(FadeTransition)))
        .fold(1, (total, camada) => total * camada.opacity.value);
    expect(opacidade('Ana Prado'), 0);
    expect(opacidade('Elenco'), 1);

    await _tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(opacidade('Ana Prado'), 1);
    await _tecla(tester, LogicalKeyboardKey.arrowUp);
    expect(opacidade('Ana Prado'), 0);
  });

  testWidgets('os dados e os títulos das seções são claros; só a sinopse é cinza', (tester) async {
    _naTv(tester);
    await tester.pumpWidget(_tela(TelaTituloTv(pagina: _filme(), elenco: _elenco)));
    await tester.pumpAndSettle();
    const tema = TemaHeisuca.glicinia;
    Color? cor(Finder texto) {
      final span = tester
          .renderObject<RenderParagraph>(find.descendant(of: texto, matching: find.byType(RichText)).first)
          .text;
      Color? achada;
      span.visitChildren((filho) {
        achada = filho.style?.color;
        return achada == null;
      });
      return achada ?? span.style?.color;
    }

    expect(cor(find.text('Elenco')), tema.texto);
    expect(cor(find.text('Dois amigos encontram uma aventura.')), tema.texto2);
    expect(cor(find.textContaining('2011')), tema.texto);
  });

  testWidgets('série: episódios à vista e a cabeça acompanha o episódio em foco', (tester) async {
    _naTv(tester);
    final tocados = <int>[];
    await tester.pumpWidget(
      _tela(
        TelaTituloTv(
          pagina: _filme(),
          temporadas: [
            _temporada(aoTocar: tocados.add),
            const TemporadaDoTitulo(chave: 't2', nome: 'Temporada 2'),
          ],
          elenco: _elenco,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('2. Nome 2')).bottom, lessThan(540 - 13));
    expect(find.text('Dois amigos encontram uma aventura.'), findsOneWidget);

    await _tecla(tester, LogicalKeyboardKey.arrowDown);
    await _tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(_emFoco(tester, const Key('heisuca-tv-title-episodio-e2')), isTrue, reason: 'entra no que vai tocar');
    expect(find.text('O que acontece no episódio 2.'), findsOneWidget);
    expect(find.text('Dois amigos encontram uma aventura.'), findsNothing);
    expect(tester.getTopLeft(find.byKey(_botaoDeTocar)).dy, greaterThan(100), reason: 'a cabeça continua na tela');

    await _tecla(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('O que acontece no episódio 3.'), findsOneWidget);
    await _tecla(tester, LogicalKeyboardKey.select);
    expect(tocados, [3]);

    expect(find.bySemanticsLabel(RegExp('1. Nome 1.*Já visto', dotAll: true)), findsOneWidget);
    await _tecla(tester, LogicalKeyboardKey.arrowUp);
    await _tecla(tester, LogicalKeyboardKey.arrowUp);
    expect(
      find.text('Dois amigos encontram uma aventura.'),
      findsOneWidget,
      reason: 'nos botões volta o resumo da série',
    );
  });

  testWidgets('o Início de uma temporada só não mostra a escolha de temporadas', (tester) async {
    _naTv(tester);
    await tester.pumpWidget(_tela(TelaTituloTv(pagina: _filme(), temporadas: [_temporada()])));
    await tester.pumpAndSettle();
    expect(find.text('Temporada 1'), findsNothing);
    expect(find.text('1. Nome 1'), findsOneWidget);
  });

  testWidgets('Detalhes abre com a sinopse inteira e a ficha técnica, e fecha com OK ou Voltar', (tester) async {
    _naTv(tester);
    final texto = List.filled(20, 'Uma frase comprida o bastante para passar das três linhas da ficha.').join(' ');
    await tester.pumpWidget(_tela(TelaTituloTv(pagina: _filme(sinopse: texto))));
    await tester.pumpAndSettle();

    Future<void> abrir() async {
      for (var i = 0; i < 5 && !_emFoco(tester, _botaoDetalhes); i++) {
        await _tecla(tester, LogicalKeyboardKey.arrowRight);
      }
      await _tecla(tester, LogicalKeyboardKey.select);
      expect(find.text(texto), findsOneWidget, reason: 'aqui a sinopse não é cortada');
      expect(find.text('Direção'), findsOneWidget);
      expect(find.text('Maria Silva'), findsOneWidget);
      expect(find.text('Não informado'), findsOneWidget);
    }

    await abrir();
    await _tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(find.text(texto), findsOneWidget, reason: 'a seta rola o texto, não fecha');
    await _tecla(tester, LogicalKeyboardKey.select);
    expect(find.text(texto), findsNothing);
    expect(_emFoco(tester, _botaoDetalhes), isTrue, reason: 'o foco volta para onde estava');

    await abrir();
    await _tecla(tester, LogicalKeyboardKey.escape);
    expect(find.text(texto), findsNothing);
  });

  testWidgets('com mais de um arquivo, Detalhes deixa escolher a versão', (tester) async {
    _naTv(tester);
    final escolhidas = <String>[];
    VersaoDoTitulo versao(String nome, {bool escolhida = false}) =>
        VersaoDoTitulo(chave: nome, nome: nome, escolhida: escolhida, aoEscolher: () => escolhidas.add(nome));
    await tester.pumpWidget(
      _tela(TelaTituloTv(pagina: _filme(versoes: [versao('4K HEVC', escolhida: true), versao('1080p H.264')]))),
    );
    await tester.pumpAndSettle();
    expect(find.text('4K HEVC'), findsNothing, reason: 'a escolha fica no painel, não na cabeça');
    await tester.tap(find.byKey(_botaoDetalhes));
    await tester.pumpAndSettle();
    expect(find.text('Versão'), findsOneWidget);
    expect(_emFoco(tester, const Key('heisuca-tv-title-versao-4K HEVC')), isTrue, reason: 'abre na que vai tocar');
    await _tecla(tester, LogicalKeyboardKey.arrowDown);
    await _tecla(tester, LogicalKeyboardKey.select);
    expect(escolhidas, ['1080p H.264']);
  });

  testWidgets('letra 2.0 com série, elenco e parecidos não estoura', (tester) async {
    _naTv(tester);
    await tester.pumpWidget(
      _tela(
        letra: 2,
        TelaTituloTv(
          pagina: _filme(aoDoInicio: () {}, restam: 'Restam 12 min', progresso: .5),
          temporadas: [
            _temporada(),
            const TemporadaDoTitulo(chave: 't2', nome: 'Temporada 2'),
          ],
          elenco: _elenco,
          parecidos: const [ItemDaFileira(chave: 'x', titulo: 'Outro filme com um nome bem comprido mesmo')],
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await _tecla(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(tester.takeException(), isNull);
  });
}
