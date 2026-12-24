import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../cgflix/cgflix_config_itens.dart';
import '../../cgflix/cgflix_configuracoes.dart';
import '../../design/componentes/botao.dart';
import '../../design/componentes/grupo_de_linhas.dart';
import '../../design/componentes/toque.dart';
import '../../design/forma.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import '../../media/account_preferences.dart';
import '../../screens/settings/settings_utils.dart';
import '../../screens/settings/subtitle_styling_screen.dart';
import '../../services/settings_mutation_service.dart';
import '../../services/settings_service.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/settings_builder.dart';
import 'cena_da_previa.dart';
import 'linha_de_idioma.dart';

/// A aparência da legenda no celular: a pessoa ajusta vendo. A cena fica parada em cima, e a legenda
/// muda nela a cada toque, no tamanho que terá com o celular deitado.
///
/// A TV e o computador seguem com a `SubtitleStylingScreen`, que aqui guarda o ajuste fino.
class TelaLegenda extends StatefulWidget {
  const TelaLegenda({super.key});

  @override
  State<TelaLegenda> createState() => _TelaLegendaState();
}

class _TelaLegendaState extends State<TelaLegenda> {
  String _idioma = '';

  @override
  Widget build(BuildContext context) => CgflixSettingsScope(child: Builder(builder: _tela));

  Widget _tela(BuildContext context) {
    final tamanho = MediaQuery.sizeOf(context);
    final folga = MediaQuery.viewPaddingOf(context);
    final deitado = tamanho.width > tamanho.height;
    final previa = _Previa(idioma: _idioma);
    final controles = _controles(context, deitado ? folga.top : 0, folga.bottom);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // A cena é escura em cima em qualquer tema.
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: TemaHeisuca.de(context).fundo,
        body: deitado
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: previa),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: folga.right),
                      child: controles,
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: folga.top + tamanho.width * 9 / 16, child: previa),
                  Expanded(child: controles),
                ],
              ),
      ),
    );
  }

  Widget _controles(BuildContext context, double emCima, double embaixo) => ListView(
    padding: EdgeInsets.only(top: emCima + Forma.espaco4, bottom: embaixo + Forma.espaco4),
    children: [
      GrupoDeLinhas(
        linhas: [
          LinhaDeIdioma(
            AccountPreferenceKey.preferredSubtitleLanguage,
            titulo: 'Idioma',
            aoSaber: (codigo) => setState(() => _idioma = codigo),
          ),
          const _Tamanho(),
          const _Cor(),
          const _Fundo(),
        ],
      ),
      GrupoDeLinhas(
        linhas: [
          LinhaQueAbre(
            titulo: 'Mais ajustes',
            detalhe: 'Posição, borda, negrito e itálico',
            aoTocar: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const SubtitleStylingScreen())).ignore(),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: GrupoDeLinhas.margem + 2),
        child: Text(
          'Vale para a legenda em texto. A que vem como imagem não muda.',
          style: Tipo.pequeno(TemaHeisuca.de(context)).copyWith(fontSize: 13),
        ),
      ),
    ],
  );
}

Future<void> _gravar(BuildContext context, Map<Pref<Object>, Object> mudancas) async {
  try {
    for (final MapEntry(key: ajuste, value: valor) in mudancas.entries) {
      if (!context.mounted) return;
      final falha = await const SettingsMutationService().write(context, ajuste, valor);
      if (falha != null && context.mounted) showErrorSnackBar(context, falha.display);
    }
  } catch (_) {
    if (context.mounted) showErrorSnackBar(context, 'Não deu para guardar a mudança. Tente de novo.');
  }
}

/// Como a legenda se separa da imagem. O app guarda borda e opacidade da caixa; a pessoa escolhe entre três.
enum _Efeito {
  sombra('Sombra'),
  caixa('Caixa'),
  nenhum('Nenhum');

  const _Efeito(this.nome);

  final String nome;

  static const _bordaPadrao = 3;
  static const _opacidadePadrao = 75;

  static _Efeito guardado(SettingsService ajustes) {
    if (ajustes.read(SettingsService.subtitleBackgroundOpacity) > 0) return caixa;
    return ajustes.read(SettingsService.subtitleBorderSize) > 0 ? sombra : nenhum;
  }

  /// O que muda ao escolher este. O que a pessoa afinou em "Mais ajustes" continua quando serve.
  Map<Pref<Object>, Object> mudancas(SettingsService ajustes) => switch (this) {
    sombra => {
      SettingsService.subtitleBackgroundOpacity: 0,
      if (ajustes.read(SettingsService.subtitleBorderSize) == 0) SettingsService.subtitleBorderSize: _bordaPadrao,
    },
    caixa => {
      if (ajustes.read(SettingsService.subtitleBackgroundOpacity) == 0)
        SettingsService.subtitleBackgroundOpacity: _opacidadePadrao,
    },
    nenhum => {SettingsService.subtitleBackgroundOpacity: 0, SettingsService.subtitleBorderSize: 0},
  };
}

/// A legenda como o player a desenha: contorno por fora da letra e, se houver, a caixa atrás.
class _Legenda extends StatelessWidget {
  const _Legenda(this.texto, {required this.escala, this.tamanho, this.efeito});

  final String texto;

  /// Quantos dp valem um ponto do ajuste. O player mede a letra em 1/720 da altura do vídeo.
  final double escala;

  /// Tamanho e efeito fixos, para a amostra; sem eles, valem os guardados.
  final double? tamanho;
  final _Efeito? efeito;

  @override
  Widget build(BuildContext context) {
    final ajustes = SettingsService.instance;
    final efeito = this.efeito;
    final bordaGuardada = ajustes.read(SettingsService.subtitleBorderSize);
    final opacidadeGuardada = ajustes.read(SettingsService.subtitleBackgroundOpacity);
    final borda = switch (efeito) {
      null || _Efeito.caixa => bordaGuardada,
      _Efeito.sombra => bordaGuardada == 0 ? _Efeito._bordaPadrao : bordaGuardada,
      _Efeito.nenhum => 0,
    };
    final opacidade = switch (efeito) {
      null => opacidadeGuardada,
      _Efeito.caixa => opacidadeGuardada == 0 ? _Efeito._opacidadePadrao : opacidadeGuardada,
      _ => 0,
    };
    final letra = TextStyle(
      fontSize: tamanho ?? ajustes.read(SettingsService.subtitleFontSize) * escala,
      height: 1.25,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
      fontWeight: ajustes.read(SettingsService.subtitleBold) ? FontWeight.w700 : FontWeight.w500,
      fontStyle: ajustes.read(SettingsService.subtitleItalic) ? FontStyle.italic : FontStyle.normal,
    );
    return MediaQuery.withNoTextScaling(
      child: ColoredBox(
        color: hexToColor(
          ajustes.read(SettingsService.subtitleBackgroundColor),
        ).withValues(alpha: (opacidade / 100).clamp(0, 1)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          child: Stack(
            children: [
              if (borda > 0)
                Text(
                  texto,
                  textAlign: TextAlign.center,
                  style: letra.copyWith(
                    foreground: Paint()
                      ..style = PaintingStyle.stroke
                      ..strokeWidth = borda * escala * 2
                      ..strokeJoin = StrokeJoin.round
                      ..color = hexToColor(ajustes.read(SettingsService.subtitleBorderColor)),
                  ),
                ),
              Text(
                texto,
                textAlign: TextAlign.center,
                style: letra.copyWith(color: hexToColor(ajustes.read(SettingsService.subtitleTextColor))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

double _escalaDoPlayer(BuildContext context) => MediaQuery.sizeOf(context).shortestSide / 720;

const _aparencia = <Pref<Object?>>[
  SettingsService.subtitleFontSize,
  SettingsService.subtitleTextColor,
  SettingsService.subtitleBorderSize,
  SettingsService.subtitleBorderColor,
  SettingsService.subtitleBackgroundColor,
  SettingsService.subtitleBackgroundOpacity,
  SettingsService.subtitleBold,
  SettingsService.subtitleItalic,
];

class _Previa extends StatelessWidget {
  const _Previa({required this.idioma});

  final String idioma;

  static const _emPortugues = 'O que dá sentido à vida?';
  static const _frases = {
    'en': 'What gives life meaning?',
    'es': '¿Qué da sentido a la vida?',
    'fr': 'Qu’est-ce qui donne un sens à la vie ?',
    'it': 'Che cosa dà senso alla vita?',
    'de': 'Was gibt dem Leben Sinn?',
    'ja': '人生に意味を与えるものは何か',
    'ko': '삶에 의미를 주는 것은 무엇일까?',
    'zh': '是什么赋予生命意义？',
  };

  @override
  Widget build(BuildContext context) {
    final folga = MediaQuery.viewPaddingOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        const CenaDaPrevia(),
        Padding(
          padding: EdgeInsets.fromLTRB(folga.left + Forma.espaco3, folga.top + 6, Forma.espaco3, 14),
          child: SettingsBuilder(
            prefs: [..._aparencia, SettingsService.subtitlePosition],
            builder: (context) => Align(
              alignment: Alignment(
                0,
                math.min(SettingsService.instance.read(SettingsService.subtitlePosition), 100) / 50 - 1,
              ),
              child: Semantics(
                label: 'Prévia da legenda',
                value: _frases[idioma] ?? _emPortugues,
                excludeSemantics: true,
                child: _Legenda(_frases[idioma] ?? _emPortugues, escala: _escalaDoPlayer(context)),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: EdgeInsets.fromLTRB(folga.left + Forma.espaco3, folga.top + Forma.espaco2, 0, 0),
            child: Semantics(
              header: true,
              label: 'Aparência da legenda',
              explicitChildNodes: true,
              child: BotaoDeIcone(
                icone: Symbols.arrow_back_rounded,
                rotulo: 'Voltar',
                sobreArte: true,
                aoTocar: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Um ajuste que se mexe ali mesmo: o nome, o valor de agora e, embaixo, o controle.
class _Ajuste extends StatelessWidget {
  const _Ajuste({required this.titulo, required this.valor, required this.controle});

  final String titulo;
  final String valor;
  final Widget controle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(GrupoDeLinhas.margem, 12, GrupoDeLinhas.margem, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        // O controle já diz o nome e o valor a quem usa leitor de tela.
        ExcludeSemantics(
          child: Row(
            children: [
              Expanded(child: Text(titulo, style: Tipo.texto(TemaHeisuca.de(context)))),
              ValorDaLinha(valor),
            ],
          ),
        ),
        controle,
      ],
    ),
  );
}

class _Tamanho extends StatelessWidget {
  const _Tamanho();

  static const _menor = 24, _maior = 60, _passo = 2;

  static String _nome(int tamanho) => switch (tamanho) {
    <= 28 => 'Pequeno',
    < 48 => 'Médio',
    < 56 => 'Grande',
    _ => 'Muito grande',
  };

  @override
  Widget build(BuildContext context) => SettingValueBuilder<int>(
    pref: SettingsService.subtitleFontSize,
    builder: (context, guardado, _) {
      final tema = TemaHeisuca.de(context);
      final tamanho = guardado.clamp(_menor, _maior);
      Widget letra(double corpo) => ExcludeSemantics(
        child: MediaQuery.withNoTextScaling(
          child: Text(
            'A',
            style: Tipo.texto(tema).copyWith(fontSize: corpo, height: 1, color: tema.texto2),
          ),
        ),
      );
      return _Ajuste(
        titulo: 'Tamanho',
        valor: _nome(guardado),
        controle: Row(
          children: [
            letra(14),
            Expanded(
              child: SliderTheme(
                data: SliderThemeData(
                  trackHeight: 4,
                  activeTrackColor: tema.texto,
                  inactiveTrackColor: tema.borda,
                  thumbColor: tema.botaoFundo,
                  overlayColor: tema.texto.withValues(alpha: 0.10),
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10, elevation: 0, pressedElevation: 0),
                  tickMarkShape: SliderTickMarkShape.noTickMark,
                  trackShape: const RoundedRectSliderTrackShape(),
                  showValueIndicator: ShowValueIndicator.never,
                ),
                child: MergeSemantics(
                  child: Semantics(
                    label: 'Tamanho',
                    child: Slider(
                      min: _menor.toDouble(),
                      max: _maior.toDouble(),
                      divisions: (_maior - _menor) ~/ _passo,
                      value: tamanho.toDouble(),
                      semanticFormatterCallback: (valor) => '${_nome(valor.round())}, ${valor.round()}',
                      onChanged: (valor) {
                        final novo = valor.round();
                        if (novo != guardado) _gravar(context, {SettingsService.subtitleFontSize: novo});
                      },
                    ),
                  ),
                ),
              ),
            ),
            letra(24),
          ],
        ),
      );
    },
  );
}

class _Cor extends StatelessWidget {
  const _Cor();

  static const _bola = 40.0;

  @override
  Widget build(BuildContext context) => SettingValueBuilder<String>(
    pref: SettingsService.subtitleTextColor,
    builder: (context, guardada, _) {
      final tema = TemaHeisuca.de(context);
      final atual = guardada.toUpperCase();
      return _Ajuste(
        titulo: 'Cor',
        valor: cgflixSubtitleColorName(atual),
        controle: Wrap(
          spacing: Forma.espaco3,
          runSpacing: Forma.espaco2,
          children: [
            // A cor escolhida em outra tela ou em versão antiga entra na fila: não some nem parece desmarcada.
            for (final cor in [...cgflixCoresDaLegenda.keys, if (!cgflixCoresDaLegenda.containsKey(atual)) atual])
              Toque(
                key: ValueKey('cor-$cor'),
                forma: const CircleBorder(),
                rotulo: 'Cor ${cgflixSubtitleColorName(cor).toLowerCase()}',
                selecionado: cor == atual,
                aoTocar: () => _gravar(context, {SettingsService.subtitleTextColor: cor}),
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: CircleBorder(
                      side: cor == atual ? BorderSide(color: tema.acento, width: 2) : BorderSide.none,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all((Forma.toqueMinimo - _bola) / 2),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: hexToColor(cor),
                        shape: BoxShape.circle,
                        border: Border.all(color: tema.borda),
                      ),
                      child: const SizedBox.square(dimension: _bola),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _Fundo extends StatelessWidget {
  const _Fundo();

  static const _altura = 76.0;

  @override
  Widget build(BuildContext context) => SettingsBuilder(
    prefs: _aparencia,
    builder: (context) {
      final tema = TemaHeisuca.de(context);
      final escolhido = _Efeito.guardado(SettingsService.instance);
      return _Ajuste(
        titulo: 'Fundo',
        valor: escolhido.nome,
        controle: Row(
          spacing: Forma.espaco2,
          children: [
            for (final efeito in _Efeito.values)
              Expanded(
                child: Toque(
                  key: ValueKey('fundo-${efeito.name}'),
                  forma: Forma.superelipse(Forma.raioMedio),
                  rotulo: 'Fundo ${efeito.nome.toLowerCase()}',
                  selecionado: efeito == escolhido,
                  excluirSemantica: true,
                  aoTocar: () => _gravar(context, efeito.mudancas(SettingsService.instance)),
                  child: Container(
                    height: _altura,
                    clipBehavior: Clip.antiAlias,
                    decoration: ShapeDecoration(shape: Forma.superelipse(Forma.raioMedio)),
                    foregroundDecoration: ShapeDecoration(
                      shape: Forma.superelipse(
                        Forma.raioMedio,
                        lado: efeito == escolhido
                            ? BorderSide(color: tema.acento, width: 2)
                            : BorderSide(color: tema.borda),
                      ),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // O pedaço de névoa entre o barco e o capim, onde a legenda cai.
                        const Positioned.fill(
                          child: OverflowBox(
                            alignment: Alignment(0.15, 0.7),
                            maxWidth: 420,
                            maxHeight: 236,
                            child: CenaDaPrevia(),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _Legenda(efeito.nome, escala: _escalaDoPlayer(context), tamanho: 18, efeito: efeito),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
