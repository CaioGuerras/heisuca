import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../design/forma.dart';
import '../../design/movimento.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import '../../focus/dpad_navigator.dart';
import '../../focus/key_event_utils.dart';
import '../../heisuca/tv/heisuca_tv_canvas.dart';
import '../../heisuca/tv/heisuca_tv_pecas.dart';
import '../navegacao_tv/trilho_da_tv.dart';
import '../tema_da_v2.dart';
import 'modelo.dart';

/// O painel "Detalhes" da ficha: a sinopse inteira de um lado; a versão e a ficha técnica do outro.
///
/// OK ou Voltar fecha, e o foco volta ao botão que abriu. ↑ e ↓ andam entre as versões e, depois delas, rolam o texto.
class DetalhesDoTituloTv extends StatefulWidget {
  const DetalhesDoTituloTv({super.key, required this.pagina});

  final PaginaDoTitulo pagina;

  /// Sem nada além do que a ficha já mostra, o botão "Detalhes" não aparece.
  static bool temConteudo(PaginaDoTitulo pagina) =>
      (pagina.sinopse ?? '').isNotEmpty || pagina.fichaTecnica.isNotEmpty || pagina.versoes.length > 1;

  static Future<void> abrir(BuildContext context, PaginaDoTitulo pagina) {
    final duracao = Movimento.tempo(context, Movimento.tela);
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: duracao,
        reverseTransitionDuration: duracao,
        pageBuilder: (_, _, _) => DetalhesDoTituloTv(pagina: pagina),
        transitionsBuilder: (_, animacao, _, filho) => FadeTransition(
          opacity: CurvedAnimation(parent: animacao, curve: Movimento.entra),
          child: filho,
        ),
      ),
    );
  }

  @override
  State<DetalhesDoTituloTv> createState() => _DetalhesDoTituloTvState();
}

class _DetalhesDoTituloTvState extends State<DetalhesDoTituloTv> {
  /// Quanto cada toque de ↑ ou ↓ rola, no canvas de 1920.
  static const double _passo = 120;

  final _texto = ScrollController();
  final _ficha = ScrollController();
  final _painel = FocusNode(debugLabel: 'detalhes-do-titulo');
  late final List<VersaoDoTitulo> _versoes = widget.pagina.versoes.length > 1 ? widget.pagina.versoes : const [];
  late final List<FocusNode> _nos = [for (final versao in _versoes) FocusNode(debugLabel: 'versao-${versao.chave}')];
  late final int _escolhida = max(0, _versoes.indexWhere((v) => v.escolhida));

  /// O OK age ao soltar: o OK segurado que abriu o painel não o fecha, e o que o fecha não o reabre.
  bool _okArmado = false;

  @override
  void dispose() {
    _texto.dispose();
    _ficha.dispose();
    _painel.dispose();
    for (final no in _nos) {
      no.dispose();
    }
    super.dispose();
  }

  void _fechar() {
    if (mounted) Navigator.of(context).pop();
  }

  void _escolher(VersaoDoTitulo versao) {
    if (!versao.escolhida) versao.aoEscolher?.call();
    _fechar();
  }

  void _rolar(ScrollController coluna, double quanto) {
    if (!coluna.hasClients) return;
    final alvo = (coluna.offset + quanto).clamp(0.0, coluna.position.maxScrollExtent);
    if (alvo == coluna.offset) return;
    final duracao = Movimento.tempo(context, Movimento.toque);
    if (duracao == Duration.zero) {
      coluna.jumpTo(alvo);
    } else {
      coluna.animateTo(alvo, duration: duracao, curve: Movimento.entra);
    }
  }

  void _andar(int passo) {
    final emFoco = _nos.indexWhere((no) => no.hasFocus);
    final alvo = emFoco + passo;
    // Subindo, o texto volta ao topo antes de o foco mudar de versão.
    final rolado = _ficha.hasClients && _ficha.offset > 0 || _texto.hasClients && _texto.offset > 0;
    if (emFoco >= 0 && alvo >= 0 && alvo < _nos.length && !(passo < 0 && rolado)) {
      _nos[alvo].requestFocus();
      return;
    }
    _rolar(_texto, passo * _passo);
    _rolar(_ficha, passo * _passo);
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent evento) {
    final tecla = evento.logicalKey;
    if (tecla.isBackKey) return handleBackKeyAction(evento, _fechar);
    if (tecla.isSelectKey) {
      if (evento is KeyDownEvent) {
        _okArmado = true;
      } else if (evento is KeyUpEvent && _okArmado) {
        _okArmado = false;
        final emFoco = _nos.indexWhere((no) => no.hasFocus);
        emFoco < 0 ? _fechar() : _escolher(_versoes[emFoco]);
      }
      return KeyEventResult.handled;
    }
    final passo = switch (tecla) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowRight => 0,
      _ => null,
    };
    if (passo == null) return KeyEventResult.ignored;
    if (passo != 0 && evento is! KeyUpEvent) _andar(passo);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tema = TrilhoDaTv.escuroDaTv(TemaHeisuca.de(context));
    final pagina = widget.pagina;
    return Focus(
      focusNode: _painel,
      autofocus: _versoes.isEmpty,
      onKeyEvent: _tecla,
      child: Theme(
        data: temaDaV2(Theme.of(context), tema),
        child: Material(
          color: tema.fundo,
          child: HeisucaTvCanvas(
            child: Builder(
              builder: (context) => Stack(
                fit: StackFit.expand,
                children: [
                  if (pagina.arte != null)
                    ExcludeSemantics(
                      child: Opacity(opacity: .16, child: pagina.arte!(context, MediaQuery.sizeOf(context))),
                    ),
                  Positioned(left: 96, top: 0, bottom: 0, width: 800, child: _coluna(_texto, _obra(tema, pagina))),
                  Positioned(left: 1180, top: 0, bottom: 0, width: 600, child: _coluna(_ficha, _dados(tema, pagina))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _coluna(ScrollController rolagem, List<Widget> filhos) => SingleChildScrollView(
    controller: rolagem,
    padding: const EdgeInsets.only(top: 160, bottom: 96),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: filhos),
  );

  List<Widget> _obra(TemaHeisuca tema, PaginaDoTitulo pagina) {
    final sinopse = pagina.sinopse ?? '';
    return [
      Semantics(
        header: true,
        child: Text(
          pagina.titulo,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: tvTexto(Tipo.titulo(tema)).copyWith(color: tema.texto, fontWeight: FontWeight.w700),
        ),
      ),
      const SizedBox(height: Forma.espaco6),
      Text(
        sinopse.isEmpty ? 'Sinopse não disponível.' : sinopse,
        style: Tipo.texto(tema).copyWith(fontSize: 26, height: 40 / 26, color: tema.texto),
      ),
    ];
  }

  List<Widget> _dados(TemaHeisuca tema, PaginaDoTitulo pagina) {
    final rotulo = Tipo.pequeno(tema).copyWith(fontSize: 24, height: 32 / 24, color: tema.texto2);
    return [
      if (_versoes.isNotEmpty) ...[
        Text('Versão', style: rotulo),
        const SizedBox(height: Forma.espaco3),
        for (final (i, versao) in _versoes.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: Forma.espaco3),
            child: _VersaoTv(
              key: Key('heisuca-tv-title-versao-${versao.chave}'),
              versao: versao,
              no: _nos[i],
              autofocus: i == _escolhida,
              aoTocar: () => _escolher(versao),
            ),
          ),
        const SizedBox(height: Forma.espaco6),
      ],
      for (final (titulo, valor) in pagina.fichaTecnica)
        Padding(
          padding: const EdgeInsets.only(bottom: Forma.espaco6),
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: rotulo),
                Text(valor, style: rotulo.copyWith(color: tema.texto)),
              ],
            ),
          ),
        ),
    ];
  }
}

/// Uma versão do arquivo. O nome pode ser comprido ("Edição do diretor · 2160p HEVC MKV"): quebra em duas linhas
/// antes de cortar.
class _VersaoTv extends StatefulWidget {
  const _VersaoTv({super.key, required this.versao, required this.no, required this.autofocus, required this.aoTocar});

  final VersaoDoTitulo versao;
  final FocusNode no;
  final bool autofocus;
  final VoidCallback aoTocar;

  @override
  State<_VersaoTv> createState() => _VersaoTvState();
}

class _VersaoTvState extends State<_VersaoTv> {
  bool _foco = false;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final letra = letraDeBotaoTv(tema, foco: _foco);
    final escolhida = widget.versao.escolhida;
    return Semantics(
      button: true,
      selected: escolhida,
      child: Focus(
        focusNode: widget.no,
        autofocus: widget.autofocus,
        onFocusChange: (foco) => setState(() => _foco = foco),
        child: GestureDetector(
          onTap: widget.aoTocar,
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
            decoration: ShapeDecoration(
              color: fundoDeBotaoTv(tema, foco: _foco, discreto: !escolhida),
              shape: Forma.superelipse(Forma.raioGrande),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(widget.versao.nome, maxLines: 2, overflow: TextOverflow.ellipsis, style: letra),
                ),
                if (escolhida) ...[
                  const SizedBox(width: Forma.espaco3),
                  Icon(Symbols.check_rounded, size: 28, color: letra.color),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
