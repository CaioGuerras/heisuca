import 'dart:async';

import 'package:flutter/material.dart';

import '../../design/componentes/botao.dart';
import '../../design/componentes/pilula_de_escolha.dart';
import '../../design/forma.dart';
import '../../design/movimento.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';
import '../../design/vibracao.dart';
import '../adicionar/tela_adicionar.dart' show TelaAdicionar;
import 'autorizar.dart';
import 'campo_de_codigo.dart';

/// "Autorizar aparelho": digita o código que está na TV e ela entra com a conta deste celular.
class TelaAutorizar extends StatefulWidget {
  const TelaAutorizar({super.key, required this.alvos});

  /// As contas que podem autorizar, como estavam ao abrir a tela.
  final List<AlvoDaAutorizacao> alvos;

  @override
  State<TelaAutorizar> createState() => _TelaAutorizarState();
}

class _TelaAutorizarState extends State<TelaAutorizar> {
  final _codigo = TextEditingController();
  final _foco = FocusNode();
  final _campo = GlobalKey();
  late AlvoDaAutorizacao? _alvo = widget.alvos.firstOrNull;
  FalhaDaAutorizacao? _falha;
  bool _desligada = false;
  bool _enviando = false;
  bool _pronto = false;

  /// Servidor e código dos envios que ficaram sem resposta: podem ter valido.
  final _semResposta = <(String, String)>{};

  bool get _variosServidores => widget.alvos.length > 1;

  @override
  void initState() {
    super.initState();
    unawaited(_conferirSeEstaLigada());
  }

  @override
  void dispose() {
    _codigo.dispose();
    _foco.dispose();
    super.dispose();
  }

  /// Sem resposta, ou com ela atrasada, não esconde o campo: quem decide é a autorização.
  Future<void> _conferirSeEstaLigada() async {
    final alvo = _alvo;
    if (alvo == null) return;
    try {
      final ligada = await alvo.ligada();
      if (mounted && alvo == _alvo && !ligada && !_enviando && !_pronto) setState(() => _desligada = true);
    } catch (_) {}
  }

  void _escolher(AlvoDaAutorizacao alvo) {
    if (alvo == _alvo) return;
    setState(() {
      _alvo = alvo;
      _falha = null;
      _desligada = false;
    });
    unawaited(_conferirSeEstaLigada());
  }

  void _aoMudar() {
    setState(() {
      if (_codigo.text.isNotEmpty) _falha = null;
    });
    if (_codigo.text.length != casasDoCodigo) return;
    // Com mais de uma conta, a pessoa confere em qual a TV vai entrar antes de enviar.
    if (!_variosServidores) return unawaited(_autorizar());
    _foco.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) => _mostrarOBotao());
  }

  /// Leva o campo ao topo: a conta e o botão vêm logo abaixo e podem estar fora da tela.
  void _mostrarOBotao() {
    final campo = _campo.currentContext;
    if (campo == null) return;
    unawaited(
      Scrollable.ensureVisible(
        campo,
        duration: Movimento.reduzido(context) ? Duration.zero : Movimento.troca,
        curve: Movimento.padrao,
      ),
    );
  }

  Future<void> _autorizar() async {
    final alvo = _alvo;
    if (alvo == null || _enviando || _codigo.text.length != casasDoCodigo) return;
    final envio = (alvo.chave, _codigo.text);
    setState(() {
      _enviando = true;
      _falha = null;
    });
    try {
      await alvo.autorizar(_codigo.text);
      if (!mounted) return;
      unawaited(Vibracao.confirmar.tocar());
      _foco.unfocus();
      setState(() {
        _enviando = false;
        _pronto = true;
      });
    } catch (erro) {
      if (!mounted) return;
      final falha = FalhaDaAutorizacao.de(erro, repetido: _semResposta.contains(envio));
      if (falha.mesmoCodigo) _semResposta.add(envio);
      setState(() {
        _enviando = false;
        _desligada = erro is ConexaoRapidaDesligada;
        _falha = _desligada ? null : falha;
      });
      if (falha.mesmoCodigo) return;
      _codigo.clear();
      if (!_desligada) _foco.requestFocus();
    }
  }

  void _outro() {
    _codigo.clear();
    setState(() => _pronto = false);
    _foco.requestFocus();
  }

  @override
  Widget build(BuildContext context) => TelaAdicionar(
    titulo: _pronto ? 'Pronto, o aparelho já pode entrar' : 'Autorizar aparelho',
    aoVoltar: () => Navigator.of(context).maybePop(),
    filhos: _pronto ? _sucesso(context) : _pedido(context),
  );

  List<Widget> _sucesso(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return [
      const SizedBox(height: Forma.espaco3),
      Semantics(
        liveRegion: true,
        child: Text(
          'Em alguns segundos ele abre com a sua conta.',
          semanticsLabel: 'Pronto, o aparelho já pode entrar. Em alguns segundos ele abre com a sua conta.',
          style: Tipo.texto(tema).copyWith(color: tema.texto2),
        ),
      ),
      const SizedBox(height: Forma.espaco6),
      Botao(rotulo: 'Concluir', expandido: true, aoTocar: () => Navigator.of(context).maybePop()),
      const SizedBox(height: Forma.espaco3),
      Botao(rotulo: 'Autorizar outro', tipo: TipoDeBotao.secundario, expandido: true, aoTocar: _outro),
    ];
  }

  List<Widget> _pedido(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final corrido = Tipo.texto(tema).copyWith(color: tema.texto2);
    final forte = TextStyle(color: tema.texto, fontWeight: FontWeight.w600);
    final alvo = _alvo;
    if (alvo == null) {
      return [
        const SizedBox(height: Forma.espaco3),
        Text('Nenhum servidor conectado aceita a Conexão Rápida agora.', style: corrido),
      ];
    }
    final conta = [
      const SizedBox(height: Forma.espaco4),
      Text.rich(
        TextSpan(
          children: [
            const TextSpan(text: 'O aparelho vai entrar como '),
            TextSpan(text: alvo.usuario, style: forte),
            const TextSpan(text: ', no servidor '),
            TextSpan(text: _servidor(alvo), style: forte),
            const TextSpan(text: '.'),
          ],
        ),
        style: corrido,
      ),
    ];
    return [
      const SizedBox(height: Forma.espaco4),
      _Passo(
        1,
        TextSpan(
          children: [
            const TextSpan(text: 'Na TV, abra o Heisuca, digite o endereço do servidor e escolha '),
            TextSpan(text: 'Conexão Rápida', style: forte),
            const TextSpan(text: ', no canto de cima. Na Android TV, é o botão com o desenho de QR.'),
          ],
        ),
      ),
      const _Passo(2, TextSpan(text: 'Digite aqui os 6 números que aparecem lá.')),
      const _Passo(3, TextSpan(text: 'A TV entra sozinha com a sua conta.')),
      if (_variosServidores) ...[
        const SizedBox(height: Forma.espaco4),
        Text('Servidor em que a TV vai entrar', style: Tipo.pequeno(tema).copyWith(color: tema.texto2)),
        Wrap(
          spacing: Forma.espaco2,
          children: [
            for (final outro in widget.alvos)
              PilulaDeEscolha(
                texto: _nome(outro),
                selecionado: outro == alvo,
                aoTocar: _enviando ? null : () => _escolher(outro),
              ),
          ],
        ),
      ],
      const SizedBox(height: Forma.espaco4),
      if (_desligada)
        _Aviso(FalhaDaAutorizacao.desligada.mensagem, cor: tema.texto)
      else ...[
        ExcludeSemantics(
          child: Text('Código da TV', style: Tipo.pequeno(tema).copyWith(color: tema.texto2)),
        ),
        const SizedBox(height: Forma.espaco2),
        CampoDeCodigo(
          key: _campo,
          controle: _codigo,
          foco: _foco,
          rotulo: 'Código da TV',
          ativo: !_enviando,
          // Com mais de um servidor, a escolha vem antes: o teclado não pode cobri-la.
          focoInicial: !_variosServidores,
          aoMudar: _aoMudar,
        ),
        if (_enviando) _Aviso('Autorizando…', cor: tema.texto2),
        if (_falha case final falha?) ...[
          _Aviso(
            _variosServidores && !falha.mesmoCodigo
                ? '${falha.mensagem} Veja também se a TV está no servidor ${_servidor(alvo)}.'
                : falha.mensagem,
            cor: tema.erro,
          ),
        ],
        if (_variosServidores) ...conta,
        // Com uma conta só, o sexto número envia sozinho: código completo e parado é falta de resposta.
        if (!_enviando && _codigo.text.length == casasDoCodigo)
          Padding(
            padding: const EdgeInsets.only(top: Forma.espaco3),
            child: Botao(rotulo: _falha == null ? 'Autorizar' : 'Tentar de novo', expandido: true, aoTocar: _autorizar),
          ),
        if (!_variosServidores) ...conta,
        const SizedBox(height: Forma.espaco3),
        Text(
          'O código vale por poucos minutos. Só autorize um aparelho que esteja com você.',
          style: Tipo.pequeno(tema).copyWith(color: tema.texto2),
        ),
      ],
    ];
  }

  /// O nome do servidor; com dois iguais, o usuário desempata.
  String _nome(AlvoDaAutorizacao alvo) {
    final repetido = widget.alvos.where((outro) => outro.servidor == alvo.servidor).length > 1;
    return repetido ? '${_servidor(alvo)} · ${alvo.usuario}' : alvo.servidor;
  }

  /// O nome do servidor; se outro tem o mesmo nome e o mesmo usuário, o endereço separa os dois.
  String _servidor(AlvoDaAutorizacao alvo) {
    final iguais = widget.alvos.where((outro) => outro.servidor == alvo.servidor && outro.usuario == alvo.usuario);
    return iguais.length > 1 ? '${alvo.servidor} (${alvo.endereco})' : alvo.servidor;
  }
}

class _Passo extends StatelessWidget {
  const _Passo(this.numero, this.texto);

  final int numero;
  final TextSpan texto;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final estilo = Tipo.texto(tema).copyWith(color: tema.texto2);
    return Padding(
      padding: const EdgeInsets.only(bottom: Forma.espaco2),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$numero',
              style: estilo.copyWith(color: tema.texto, fontWeight: FontWeight.w600, fontFeatures: Tipo.algarismos),
            ),
            const SizedBox(width: Forma.espaco3),
            Expanded(child: Text.rich(texto, style: estilo)),
          ],
        ),
      ),
    );
  }
}

/// Andamento ou problema, lido em voz alta assim que aparece.
class _Aviso extends StatelessWidget {
  const _Aviso(this.texto, {required this.cor});

  final String texto;
  final Color cor;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Forma.espaco3),
    child: Semantics(
      liveRegion: true,
      child: Text(texto, style: Tipo.pequeno(TemaHeisuca.de(context)).copyWith(color: cor)),
    ),
  );
}
