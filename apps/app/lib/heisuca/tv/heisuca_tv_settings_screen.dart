import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../design/forma.dart';
import '../../design/movimento.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import '../../features/tema_da_v2.dart';
import '../../profiles/active_profile_provider.dart';
import '../../providers/multi_server_provider.dart';
import '../../providers/theme_provider.dart';
import '../../screens/profile/profile_switch_screen.dart';
import '../../screens/settings/about_screen.dart';
import '../../screens/updates/update_settings_screen.dart';
import '../../services/jellyfin_client.dart';
import '../../services/relatorio_de_diagnostico.dart';
import '../../services/settings_service.dart';
import '../../services/settings_service.dart' as settings;
import '../../services/updates/pagina_na_loja.dart';
import '../../services/updates/update_controller.dart';
import '../../utils/app_logger.dart';
import '../theme/heisuca_base.dart';
import 'heisuca_tv_area_segura.dart';
import 'heisuca_tv_canvas.dart';
import 'heisuca_tv_pecas.dart';

/// Ajustes do Heisuca na TV, no mesmo desenho do app da Samsung: uma coluna central, sem caixas, com o nome à
/// esquerda e o valor à direita.
///
/// ↑ e ↓ andam pelas linhas, ← e → trocam o valor e OK avança para o próximo ou abre a tela. Só a linha com foco
/// acende (fundo branco, texto escuro) e mostra a explicação; ela nunca muda de altura com o foco.
class HeisucaTvSettingsScreen extends StatefulWidget {
  const HeisucaTvSettingsScreen({super.key, this.montarDiagnostico = montarRelatorioDeDiagnostico});

  /// Monta o texto do "Enviar diagnóstico"; os testes trocam para não ler o aparelho.
  final Future<String> Function() montarDiagnostico;

  /// Medidas na tela de referência da TV ([HeisucaTvCanvas], 1920 de largura).
  static const double largura = 1120;
  static const double alturaDaLinha = 76;
  static const double respiroDaLinha = 28;

  /// Acima desta ampliação da letra, a explicação fica sempre à vista e pode quebrar linha: assim o foco continua
  /// sem mexer na altura.
  static const double letraNormalMaxima = 1.3;

  @override
  State<HeisucaTvSettingsScreen> createState() => _HeisucaTvSettingsScreenState();
}

class _HeisucaTvSettingsScreenState extends State<HeisucaTvSettingsScreen> {
  static const _tamanhos = [28, 38, 48];

  late bool _portugues = _ler(SettingsService.heisucaPreferPortugueseAudio, false);
  late LegendaDaTv _legenda = _ler(SettingsService.heisucaTvLegenda, LegendaDaTv.automatica);
  late int _tamanho = _ler(SettingsService.subtitleFontSize, 38);
  late bool _aindaEstaAi = _ler(SettingsService.stillWatchingEpisodes, 3) > 0;
  late bool _playerDoAndroid = _ler(SettingsService.useExoPlayer, true);
  late bool _desempenho = _ler(SettingsService.showPerformanceOverlay, false);

  bool _enviando = false;

  /// O resultado do último envio; nulo enquanto ninguém mandou nada.
  EnvioDoDiagnostico? _envio;

  static T _ler<T>(Pref<T> pref, T padrao) => SettingsService.instanceOrNull?.read(pref) ?? padrao;

  void _gravar<T>(Pref<T> pref, T valor, VoidCallback mudar) {
    setState(mudar);
    final gravacao = SettingsService.instanceOrNull?.write(pref, valor);
    if (gravacao != null) unawaited(gravacao);
  }

  /// Vizinho de [atual] em [opcoes], dando a volta nas pontas. Valor de fora da lista conta como o primeiro.
  static T _vizinho<T>(List<T> opcoes, T atual, int passo) {
    final i = opcoes.indexOf(atual);
    return opcoes[((i < 0 ? 0 : i) + passo) % opcoes.length];
  }

  void _trocarTema() {
    final temas = context.read<ThemeProvider?>();
    if (temas == null) return;
    temas.setThemeMode(temas.themeMode == settings.ThemeMode.sumi ? settings.ThemeMode.oled : settings.ThemeMode.sumi);
  }

  /// O diagnóstico só sai daqui, no OK da pessoa, e só para o servidor dela.
  Future<void> _enviarDiagnostico(JellyfinClient servidor) async {
    if (_enviando) return;
    setState(() => _enviando = true);
    EnvioDoDiagnostico envio;
    try {
      envio = await servidor.enviarDiagnostico(await widget.montarDiagnostico());
    } catch (e, st) {
      appLogger.w('Não deu para montar o diagnóstico', error: e, stackTrace: st);
      envio = EnvioDoDiagnostico.falhou;
    }
    if (!mounted) return;
    setState(() {
      _enviando = false;
      _envio = envio;
    });
  }

  void _abrir(Widget tela) => unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => tela)));

  Future<void> _sair() async {
    final confirmado = await ConfirmarSaidaTv.mostrar(context);
    if (confirmado && mounted) unawaited(SystemNavigator.pop());
  }

  List<Widget> _reproducao() => [
    _LinhaDeAjuste(
      'Áudio padrão',
      valor: _portugues ? 'Português' : 'Do servidor',
      dica: _portugues
          ? 'Dublado quando houver; senão, o do servidor'
          : 'Segue as preferências da sua conta no servidor',
      focoInicial: true,
      aoTrocar: (_) =>
          _gravar(SettingsService.heisucaPreferPortugueseAudio, !_portugues, () => _portugues = !_portugues),
    ),
    _LinhaDeAjuste(
      'Legenda padrão',
      valor: switch (_legenda) {
        LegendaDaTv.automatica => 'Automática',
        LegendaDaTv.portugues => 'Sempre em português',
        LegendaDaTv.soForcadas => 'Só as forçadas',
      },
      dica: switch (_legenda) {
        LegendaDaTv.automatica => 'Segue as preferências da sua conta no servidor',
        LegendaDaTv.portugues => 'Liga a legenda em português mesmo com áudio dublado',
        LegendaDaTv.soForcadas => 'Desligada, a não ser as falas de placa e de outra língua',
      },
      aoTrocar: (passo) {
        final nova = _vizinho(LegendaDaTv.values, _legenda, passo);
        _gravar(SettingsService.heisucaTvLegenda, nova, () => _legenda = nova);
      },
    ),
    _LinhaDeAjuste(
      'Tamanho da legenda',
      valor: switch (_tamanho) {
        <= 28 => 'Pequeno ($_tamanho)',
        >= 48 => 'Grande ($_tamanho)',
        _ => 'Normal ($_tamanho)',
      },
      dica: 'Vale para a legenda em texto; a de imagem não muda',
      aoTrocar: (passo) {
        final novo = _vizinho(_tamanhos, _tamanhos.contains(_tamanho) ? _tamanho : 38, passo);
        _gravar(SettingsService.subtitleFontSize, novo, () => _tamanho = novo);
      },
    ),
    _LinhaDeAjuste(
      'Ainda está aí?',
      valor: _aindaEstaAi ? 'Após 3 episódios' : 'Desligado',
      dica: _aindaEstaAi
          ? 'Pergunta se você continua assistindo depois de 3 episódios seguidos'
          : 'Os episódios seguem sem perguntar nada',
      aoTrocar: (_) =>
          _gravar(SettingsService.stillWatchingEpisodes, _aindaEstaAi ? 0 : 3, () => _aindaEstaAi = !_aindaEstaAi),
    ),
    if (Platform.isAndroid)
      _LinhaDeAjuste(
        'Player de vídeo',
        valor: _playerDoAndroid ? 'Android (recomendado)' : 'mpv',
        dica: _playerDoAndroid
            ? 'Usa o decodificador da TV; é o mais fluido'
            : 'Mantém o estilo da legenda de anime; em TV simples pode travar',
        aoTrocar: (_) =>
            _gravar(SettingsService.useExoPlayer, !_playerDoAndroid, () => _playerDoAndroid = !_playerDoAndroid),
      ),
  ];

  List<Widget> _aplicativo(BuildContext context) {
    final atualizacoes = context.watch<UpdateController?>();
    final servidor = context
        .watch<MultiServerProvider?>()
        ?.serverManager
        .navigationOnlineClients
        .values
        .whereType<JellyfinClient>()
        .where((cliente) => cliente.recebeDiagnostico)
        .firstOrNull;
    final perfil = context.watch<ActiveProfileProvider?>()?.active?.displayName ?? 'Família';
    final oled =
        (context.watch<ThemeProvider?>()?.themeMode ?? _ler(SettingsService.themeMode, settings.ThemeMode.oled)) ==
        settings.ThemeMode.sumi;
    return [
      _LinhaDeAjuste(
        'Perfil',
        valor: perfil,
        dica: 'Trocar de perfil ou de conta',
        aoAbrir: () => _abrir(const ProfileSwitchScreen(requireSelection: false)),
      ),
      _LinhaDeAjuste(
        'Tema',
        valor: oled ? 'OLED' : 'Glicínia',
        dica: oled ? 'O mesmo visual com fundo preto total, para telas OLED' : 'Escuro, com destaque lilás (padrão)',
        aoTrocar: (_) => _trocarTema(),
      ),
      _LinhaDeAjuste(
        'Desempenho na tela',
        valor: _desempenho ? 'Ligado' : 'Desligado',
        dica: 'Mostra os números do vídeo por cima do filme',
        aoTrocar: (_) =>
            _gravar(SettingsService.showPerformanceOverlay, !_desempenho, () => _desempenho = !_desempenho),
      ),
      if (servidor != null)
        _LinhaDeAjuste(
          'Enviar diagnóstico',
          valor: _enviando
              ? 'Enviando…'
              : switch (_envio) {
                  null => null,
                  EnvioDoDiagnostico.enviado => 'Enviado',
                  EnvioDoDiagnostico.naoRecebe => 'Não disponível',
                  EnvioDoDiagnostico.falhou => 'Não foi enviado',
                },
          dica: switch (_enviando ? null : _envio) {
            null => 'Manda ao seu servidor o modelo da TV, a fluidez e os erros do app',
            EnvioDoDiagnostico.enviado => 'O seu servidor recebeu; avise quem cuida dele',
            EnvioDoDiagnostico.naoRecebe => 'Este servidor não recebe diagnósticos',
            EnvioDoDiagnostico.falhou => 'Confira a internet da TV e aperte OK para tentar de novo',
          },
          aoAbrir: () => unawaited(_enviarDiagnostico(servidor)),
          mostraSeta: false,
        ),
      if (atualizacoes?.permiteAjustes == true)
        _LinhaDeAjuste(
          'Atualizações',
          valor: atualizacoes!.oferta != null ? 'Versão nova' : 'Canal ${atualizacoes.canal}',
          dica: 'Procurar versão nova e escolher entre Estável e Beta',
          aoAbrir: () => _abrir(const UpdateSettingsScreen()),
        )
      else if (atualizacoes?.pelaLoja == true)
        _LinhaDeAjuste(
          'Atualizações',
          valor: 'Pela Play Store',
          dica: 'Abre a página do Heisuca na loja',
          aoAbrir: () => unawaited(abrirPaginaNaLoja()),
        ),
      _LinhaDeAjuste(
        'Sobre',
        valor: 'Heisuca 2.0',
        dica: 'Versão, código aberto e agradecimentos',
        aoAbrir: () => _abrir(const AboutScreen()),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => HeisucaTvCanvas(
    child: SobOTemaDaV2(
      child: Builder(
        builder: (context) {
          final tema = TemaHeisuca.de(context);
          return Scaffold(
            backgroundColor: tema.fundo,
            body: HeisucaTvAreaSegura(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: HeisucaTvSettingsScreen.largura),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Ajustes',
                          style: tvTexto(
                            Tipo.titulo(tema),
                          ).copyWith(fontSize: 42, height: 54 / 42, fontWeight: FontWeight.w600, letterSpacing: -0.84),
                        ),
                      ),
                      const SizedBox(height: Forma.espaco3),
                      Expanded(
                        child: HeisucaTvBordasSuaves(
                          altura: HeisucaBase.espaco8,
                          child: FocusTraversalGroup(
                            policy: WidgetOrderTraversalPolicy(),
                            child: ListView(
                              padding: const EdgeInsets.symmetric(vertical: HeisucaBase.espaco8),
                              children: [
                                const _Grupo('Reprodução'),
                                ..._reproducao(),
                                const SizedBox(height: Forma.espaco6),
                                const _Grupo('Aplicativo'),
                                ..._aplicativo(context),
                                const SizedBox(height: HeisucaBase.espaco8),
                                _LinhaDeAjuste(
                                  'Sair',
                                  valor: null,
                                  dica: 'Fechar o app',
                                  aoAbrir: _sair,
                                  mostraSeta: false,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

/// Nome do grupo de linhas ("Reprodução", "Aplicativo").
class _Grupo extends StatelessWidget {
  const _Grupo(this.nome);

  final String nome;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return Padding(
      padding: const EdgeInsets.only(left: HeisucaTvSettingsScreen.respiroDaLinha, bottom: Forma.espaco2),
      child: Semantics(
        header: true,
        child: Text(nome, style: _letra(tema).copyWith(color: tema.texto2)),
      ),
    );
  }
}

/// Letra de 24 px das linhas, em peso normal.
TextStyle _letra(TemaHeisuca tema) => letraDeBotaoTv(tema, foco: false).copyWith(fontWeight: FontWeight.w400);

/// Uma linha dos Ajustes: [aoTrocar] recebe -1 (←) ou 1 (→ e OK); [aoAbrir] é a linha que leva a outra tela.
class _LinhaDeAjuste extends StatefulWidget {
  _LinhaDeAjuste(
    this.titulo, {
    required this.valor,
    required this.dica,
    this.aoTrocar,
    this.aoAbrir,
    this.focoInicial = false,
    this.mostraSeta = true,
  }) : assert((aoTrocar == null) != (aoAbrir == null)),
       super(key: ValueKey('tv-ajuste-$titulo'));

  final String titulo;
  final String? valor;
  final String dica;
  final ValueChanged<int>? aoTrocar;
  final VoidCallback? aoAbrir;
  final bool focoInicial;

  /// O › das linhas que abrem outra tela; Sair não leva a lugar nenhum e fica sem.
  final bool mostraSeta;

  @override
  State<_LinhaDeAjuste> createState() => _LinhaDeAjusteState();
}

class _LinhaDeAjusteState extends State<_LinhaDeAjuste> {
  bool _foco = false;

  void _ativar() {
    final abrir = widget.aoAbrir;
    if (abrir != null) {
      abrir();
    } else {
      widget.aoTrocar!(1);
    }
  }

  /// ← e → só são desta linha quando há valor para trocar.
  KeyEventResult _tecla(FocusNode _, KeyEvent evento) {
    final trocar = widget.aoTrocar;
    final passo = switch (evento.logicalKey) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      _ => 0,
    };
    if (trocar == null || passo == 0) return KeyEventResult.ignored;
    if (evento is! KeyUpEvent) trocar(passo);
    return KeyEventResult.handled;
  }

  void _aoFocar(bool foco) {
    if (foco == _foco) return;
    setState(() => _foco = foco);
    if (!foco) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: Movimento.tempo(context, Movimento.tela),
          curve: Movimento.padrao,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final letraGrande = MediaQuery.textScalerOf(context).scale(1) > HeisucaTvSettingsScreen.letraNormalMaxima;
    final corDoTexto = _foco ? tema.botaoTexto : tema.texto;
    final corDaDica = _foco ? tema.botaoTexto.withValues(alpha: 0.75) : tema.texto2;
    final nome = Text(widget.titulo, style: letraDeBotaoTv(tema, foco: _foco));
    final dica = Text(
      widget.dica,
      maxLines: letraGrande ? null : 1,
      overflow: letraGrande ? null : TextOverflow.ellipsis,
      style: _letra(tema).copyWith(color: corDaDica, height: 30 / 24),
    );
    final valor = _Valor(
      widget.valor,
      troca: widget.aoTrocar != null,
      abre: widget.mostraSeta,
      foco: _foco,
      estilo: _letra(tema).copyWith(color: corDoTexto),
    );
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _tecla,
      child: Semantics(
        container: true,
        button: true,
        label: _rotuloFalado(widget.titulo, widget.valor),
        hint: widget.dica,
        onTap: _ativar,
        child: FocusableActionDetector(
          autofocus: widget.focoInicial,
          onFocusChange: _aoFocar,
          mouseCursor: SystemMouseCursors.click,
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _ativar();
                return null;
              },
            ),
          },
          child: ExcludeSemantics(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _ativar,
              child: Stack(
                children: [
                  // Filete entre as linhas: some sob a linha acesa.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 1,
                    child: ColoredBox(color: tema.texto.withValues(alpha: 0.08)),
                  ),
                  AnimatedContainer(
                    duration: Movimento.tempo(context, Movimento.toque),
                    curve: Movimento.entra,
                    constraints: const BoxConstraints(minHeight: HeisucaTvSettingsScreen.alturaDaLinha),
                    padding: EdgeInsets.symmetric(
                      horizontal: HeisucaTvSettingsScreen.respiroDaLinha,
                      vertical: letraGrande ? Forma.espaco4 : 0,
                    ),
                    decoration: ShapeDecoration(
                      shape: Forma.superelipse(Forma.raioMedio),
                      color: _foco ? tema.botaoFundo : tema.botaoFundo.withValues(alpha: 0),
                    ),
                    // Letra grande: a explicação usa a largura toda, e o valor desce quando não cabe ao lado do nome.
                    child: letraGrande
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: Forma.espaco6,
                                children: [nome, valor],
                              ),
                              dica,
                            ],
                          )
                        : Row(
                            children: [
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [nome, if (_foco) dica],
                                ),
                              ),
                              const SizedBox(width: Forma.espaco6),
                              valor,
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// O que o leitor de tela fala da linha: "Tema, Glicínia".
String _rotuloFalado(String titulo, String? valor) => valor == null ? titulo : '$titulo, $valor';

/// Valor atual à direita. Linha que troca mostra ‹ e › por fora do texto, só com foco (o texto não anda); linha que
/// abre outra tela termina em ›.
class _Valor extends StatelessWidget {
  const _Valor(this.texto, {required this.troca, required this.abre, required this.foco, required this.estilo});

  final String? texto;
  final bool troca;
  final bool abre;
  final bool foco;
  final TextStyle estilo;

  static const double _larguraDaSeta = 24;

  @override
  Widget build(BuildContext context) {
    final valor = texto;
    // A folga entre o valor e as setas cresce com a letra; fixa, elas encostam no texto em 200 %.
    final escala = MediaQuery.textScalerOf(context).scale(1);
    final folga = HeisucaTvSettingsScreen.respiroDaLinha * escala;
    final seta = _larguraDaSeta * escala;
    if (!troca) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (valor != null) Text(valor, style: estilo),
          if (abre)
            Container(
              constraints: BoxConstraints(minWidth: folga),
              alignment: Alignment.centerRight,
              child: Text('›', style: estilo),
            ),
        ],
      );
    }
    return Padding(
      padding: EdgeInsets.only(left: seta, right: folga),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Text(valor ?? '', style: estilo),
          if (foco) ...[
            Positioned(
              left: -seta,
              child: Text('‹', style: estilo),
            ),
            Positioned(
              right: -seta,
              child: Text('›', style: estilo),
            ),
          ],
        ],
      ),
    );
  }
}
