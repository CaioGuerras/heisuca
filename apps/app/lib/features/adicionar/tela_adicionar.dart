import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../design/componentes/botao.dart';
import '../../design/componentes/topo_de_tela.dart';
import '../../design/componentes/toque.dart';
import '../../design/forma.dart';
import '../../design/tema.dart';
import '../../design/tipo.dart';

/// Um servidor que o celular já conhece ou achou na rede da casa.
class ServidorAchado {
  const ServidorAchado({required this.chave, required this.nome, required this.jaUsado, required this.aoConectar});

  final String chave;
  final String nome;

  /// Já foi usado neste celular. Falso: respondeu agora, na rede.
  final bool jaUsado;
  final VoidCallback aoConectar;
}

/// Uma saída que não é digitar o endereço ("Entrar com a conta Plex").
class OutroJeito {
  const OutroJeito({required this.titulo, required this.aoTocar});

  final String titulo;
  final VoidCallback aoTocar;
}

const double _margem = 22;
const double _larguraMaxima = 560;

/// Moldura das três etapas de "Adicionar servidor" no celular: voltar, uma pergunta grande e o que responde a ela.
class TelaAdicionar extends StatelessWidget {
  const TelaAdicionar({super.key, required this.titulo, required this.aoVoltar, required this.filhos});

  final String titulo;
  final VoidCallback aoVoltar;
  final List<Widget> filhos;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final folga = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: tema.fundo,
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _larguraMaxima),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TopoDeTela(aoVoltar: aoVoltar),
                Expanded(
                  child: ListView(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(_margem, Forma.espaco3, _margem, Forma.espaco6 + folga.bottom),
                    children: [
                      Semantics(header: true, child: Text(titulo, style: _pergunta(tema))),
                      ...filhos,
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static TextStyle _pergunta(TemaHeisuca t) =>
      Tipo.titulo(t).copyWith(fontSize: 31, height: 1.2, fontWeight: FontWeight.w600, letterSpacing: -0.4);
}

/// Primeira etapa: o endereço, os servidores achados na rede e os outros jeitos de entrar.
class EtapaDoEndereco extends StatelessWidget {
  const EtapaDoEndereco({
    super.key,
    required this.endereco,
    required this.foco,
    required this.procurando,
    required this.erro,
    required this.achados,
    required this.outros,
    required this.aoMudar,
    required this.aoContinuar,
    required this.aoVoltar,
  });

  final TextEditingController endereco;
  final FocusNode foco;
  final bool procurando;
  final String? erro;
  final List<ServidorAchado> achados;
  final List<OutroJeito> outros;
  final VoidCallback aoMudar;
  final VoidCallback aoContinuar;
  final VoidCallback aoVoltar;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return TelaAdicionar(
      titulo: 'Onde estão seus filmes?',
      aoVoltar: aoVoltar,
      filhos: [
        const SizedBox(height: 24),
        CampoGrande(
          controle: endereco,
          foco: foco,
          rotulo: 'Endereço do servidor',
          teclado: TextInputType.url,
          acao: TextInputAction.go,
          preenchimento: const [AutofillHints.url],
          ativo: !procurando,
          aoMudar: aoMudar,
          aoEnviar: aoContinuar,
        ),
        if (erro case final erro?)
          _Erro(erro)
        else ...[
          const SizedBox(height: Forma.espaco3),
          Text('Pode ser Jellyfin ou Emby. O Heisuca descobre sozinho.', style: Tipo.pequeno(tema)),
        ],
        // O botão só aparece quando há o que procurar: vazio, a tela fica com uma pergunta e um campo.
        ValueListenableBuilder(
          valueListenable: endereco,
          builder: (context, valor, _) {
            if (valor.text.trim().isEmpty && !procurando) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: Forma.espaco6),
              child: Botao(
                rotulo: procurando ? 'Procurando o servidor…' : 'Continuar',
                expandido: true,
                aoTocar: procurando ? null : aoContinuar,
              ),
            );
          },
        ),
        if (achados.isNotEmpty) const SizedBox(height: 34 - Forma.espaco2),
        // Um botão branco por vez: o "Conectar" só é o principal quando é o único caminho à vista.
        ValueListenableBuilder(
          valueListenable: endereco,
          builder: (context, valor, _) => Column(
            children: [
              for (final servidor in achados)
                _LinhaDoServidor(
                  servidor: servidor,
                  ativo: !procurando,
                  principal: achados.length == 1 && valor.text.trim().isEmpty,
                ),
            ],
          ),
        ),
        if (outros.isNotEmpty) ...[
          const SizedBox(height: 36),
          Divider(height: 1, thickness: 1, color: tema.borda),
          for (final outro in outros) ...[
            _LinhaDoOutroJeito(outro: outro),
            Divider(height: 1, thickness: 1, color: tema.borda),
          ],
        ],
      ],
    );
  }
}

/// Segunda etapa: a conta no servidor escolhido.
class EtapaDaConta extends StatelessWidget {
  const EtapaDaConta({
    super.key,
    required this.servidor,
    required this.produto,
    required this.usuario,
    required this.senha,
    required this.focoDoUsuario,
    required this.focoDaSenha,
    required this.senhaVisivel,
    required this.ocupado,
    required this.erro,
    required this.aoMudar,
    required this.aoMostrarSenha,
    required this.aoEntrar,
    required this.aoTrocar,
    required this.aoVoltar,
    this.aoUsarOutroAparelho,
  });

  final String servidor;

  /// "Jellyfin 10.11.2": o que o app descobriu sozinho.
  final String produto;
  final TextEditingController usuario;
  final TextEditingController senha;
  final FocusNode focoDoUsuario;
  final FocusNode focoDaSenha;
  final bool senhaVisivel;
  final bool ocupado;
  final String? erro;
  final VoidCallback aoMudar;
  final VoidCallback aoMostrarSenha;
  final VoidCallback aoEntrar;
  final VoidCallback aoTrocar;
  final VoidCallback aoVoltar;

  /// Quick Connect. Nulo quando o servidor não oferece.
  final VoidCallback? aoUsarOutroAparelho;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return TelaAdicionar(
      titulo: 'Entre na sua conta',
      aoVoltar: aoVoltar,
      filhos: [
        const SizedBox(height: Forma.espaco4),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    servidor,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Tipo.texto(tema).copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(produto, style: Tipo.pequeno(tema)),
                ],
              ),
            ),
            const SizedBox(width: Forma.espaco3),
            Botao(rotulo: 'Trocar', tipo: TipoDeBotao.secundario, aoTocar: ocupado ? null : aoTrocar),
          ],
        ),
        const SizedBox(height: 24),
        AutofillGroup(
          child: Column(
            children: [
              CampoGrande(
                controle: usuario,
                foco: focoDoUsuario,
                rotulo: 'Usuário',
                acao: TextInputAction.next,
                preenchimento: const [AutofillHints.username],
                ativo: !ocupado,
                aoMudar: aoMudar,
                aoEnviar: focoDaSenha.requestFocus,
              ),
              const SizedBox(height: Forma.espaco3),
              CampoGrande(
                controle: senha,
                foco: focoDaSenha,
                rotulo: 'Senha',
                acao: TextInputAction.go,
                preenchimento: const [AutofillHints.password],
                escondido: !senhaVisivel,
                ativo: !ocupado,
                aoMudar: aoMudar,
                aoEnviar: aoEntrar,
                fim: BotaoDeIcone(
                  icone: senhaVisivel ? Symbols.visibility_off_rounded : Symbols.visibility_rounded,
                  rotulo: senhaVisivel ? 'Esconder senha' : 'Mostrar senha',
                  aoTocar: aoMostrarSenha,
                ),
              ),
            ],
          ),
        ),
        if (erro case final erro?)
          _Erro(erro)
        else ...[
          const SizedBox(height: Forma.espaco3),
          Text('Deixe vazio se a sua conta não tem senha.', style: Tipo.pequeno(tema)),
        ],
        const SizedBox(height: Forma.espaco6),
        Botao(rotulo: ocupado ? 'Entrando…' : 'Entrar', expandido: true, aoTocar: ocupado ? null : aoEntrar),
        if (aoUsarOutroAparelho case final abrir?) ...[
          const SizedBox(height: Forma.espaco3),
          Botao(
            rotulo: 'Usar Quick Connect',
            tipo: TipoDeBotao.secundario,
            expandido: true,
            aoTocar: ocupado ? null : abrir,
          ),
        ],
      ],
    );
  }
}

/// Terceira etapa, só do Quick Connect: o código para aprovar em um aparelho que já entrou.
class EtapaDoCodigo extends StatelessWidget {
  const EtapaDoCodigo({super.key, required this.codigo, required this.erro, required this.aoCancelar});

  final String codigo;
  final String? erro;
  final VoidCallback aoCancelar;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return TelaAdicionar(
      titulo: 'Aprove em outro aparelho',
      aoVoltar: aoCancelar,
      filhos: [
        const SizedBox(height: Forma.espaco4),
        Text(
          'Em outro celular que já entrou, abra o Heisuca, toque na sua foto e em "Autorizar aparelho". '
          'Depois digite este código. No Jellyfin pelo navegador, a opção fica no seu perfil, em Quick Connect.',
          style: Tipo.texto(tema).copyWith(color: tema.texto2),
        ),
        const SizedBox(height: 36),
        Semantics(
          label: 'Código ${codigo.split('').join(' ')}',
          excludeSemantics: true,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              codigo,
              style: Tipo.destaque(
                tema,
              ).copyWith(fontSize: 56, letterSpacing: 8, fontWeight: FontWeight.w600, fontFeatures: Tipo.algarismos),
            ),
          ),
        ),
        const SizedBox(height: Forma.espaco4),
        if (erro case final erro?)
          _Erro(erro)
        else
          Text('Esperando você aprovar. A tela segue sozinha.', style: Tipo.pequeno(tema)),
        const SizedBox(height: 36),
        Botao(rotulo: 'Cancelar', tipo: TipoDeBotao.secundario, expandido: true, aoTocar: aoCancelar),
      ],
    );
  }
}

/// Campo de texto de 60 px, com a borda na cor do tema enquanto a pessoa digita.
class CampoGrande extends StatelessWidget {
  const CampoGrande({
    super.key,
    required this.controle,
    required this.foco,
    required this.rotulo,
    required this.aoMudar,
    required this.aoEnviar,
    this.teclado,
    this.acao,
    this.preenchimento,
    this.escondido = false,
    this.ativo = true,
    this.fim,
  });

  final TextEditingController controle;
  final FocusNode foco;
  final String rotulo;
  final VoidCallback aoMudar;
  final VoidCallback aoEnviar;
  final TextInputType? teclado;
  final TextInputAction? acao;
  final Iterable<String>? preenchimento;
  final bool escondido;
  final bool ativo;
  final Widget? fim;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return ListenableBuilder(
      listenable: foco,
      builder: (context, campo) => DecoratedBox(
        decoration: ShapeDecoration(
          color: tema.superficie,
          shape: Forma.superelipse(14, lado: BorderSide(color: foco.hasFocus ? tema.acento : tema.borda, width: 1.5)),
        ),
        child: campo,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controle,
                focusNode: foco,
                readOnly: !ativo,
                obscureText: escondido,
                keyboardType: teclado,
                textInputAction: acao,
                autofillHints: preenchimento,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: (_) => aoMudar(),
                onSubmitted: (_) => aoEnviar(),
                cursorColor: tema.acento,
                style: Tipo.texto(tema).copyWith(fontSize: 18, letterSpacing: 0),
                decoration: InputDecoration(
                  labelText: rotulo,
                  labelStyle: Tipo.texto(tema).copyWith(fontSize: 18, letterSpacing: 0, color: tema.texto2),
                  floatingLabelStyle: Tipo.texto(tema).copyWith(letterSpacing: 0, color: tema.texto2),
                  filled: false,
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                ),
              ),
            ),
            if (fim case final fim?) Padding(padding: const EdgeInsets.only(right: 6), child: fim),
          ],
        ),
      ),
    );
  }
}

class _Erro extends StatelessWidget {
  const _Erro(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return Padding(
      padding: const EdgeInsets.only(top: Forma.espaco3),
      child: Semantics(
        liveRegion: true,
        child: Text(texto, style: Tipo.pequeno(tema).copyWith(color: tema.erro)),
      ),
    );
  }
}

class _LinhaDoServidor extends StatelessWidget {
  const _LinhaDoServidor({required this.servidor, required this.ativo, required this.principal});

  final ServidorAchado servidor;
  final bool ativo;
  final bool principal;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Forma.espaco2),
      child: Row(
        children: [
          Icon(servidor.jaUsado ? Symbols.dns_rounded : Symbols.wifi_rounded, color: tema.acento),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  servidor.nome,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Tipo.texto(tema).copyWith(fontSize: 18, height: 1.25, fontWeight: FontWeight.w600),
                ),
                Text(servidor.jaUsado ? 'Já usado neste celular' : 'Encontrado na sua rede', style: Tipo.pequeno(tema)),
              ],
            ),
          ),
          const SizedBox(width: Forma.espaco3),
          MergeSemantics(
            child: Semantics(
              hint: servidor.nome,
              child: Botao(
                rotulo: 'Conectar',
                tipo: principal ? TipoDeBotao.principal : TipoDeBotao.secundario,
                aoTocar: ativo ? servidor.aoConectar : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinhaDoOutroJeito extends StatelessWidget {
  const _LinhaDoOutroJeito({required this.outro});

  final OutroJeito outro;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return Toque(
      forma: const RoundedRectangleBorder(),
      rotulo: outro.titulo,
      excluirSemantica: true,
      aoTocar: outro.aoTocar,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Row(
          children: [
            Expanded(child: Text(outro.titulo, style: Tipo.texto(tema))),
            const SizedBox(width: Forma.espaco3),
            Icon(Symbols.chevron_right_rounded, size: 22, color: tema.texto2),
          ],
        ),
      ),
    );
  }
}
