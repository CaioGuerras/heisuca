import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../cgflix/cgflix_idiomas.dart';
import '../../design/componentes/grupo_de_linhas.dart';
import '../../design/componentes/painel_de_escolha.dart';
import '../../i18n/strings.g.dart';
import '../../media/account_preferences.dart';
import '../../media/account_preferences_target.dart';
import '../../providers/account_preferences_controller.dart';
import '../../screens/settings/account_preferences_screen.dart';
import '../../services/account_preferences_accounts.dart';
import '../../services/account_preferences_repository.dart';
import '../../services/settings_service.dart';
import '../../utils/language_codes.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/settings_builder.dart';

/// "Áudio" ou "Legenda" nas Configurações do celular: mostra e troca o idioma guardado **na conta**,
/// que o servidor aplica em qualquer aparelho.
///
/// O áudio tem um segundo dono, a preferência deste aparelho por português
/// ([SettingsService.heisucaPreferPortugueseAudio]), que passa na frente da conta. A linha mostra quem
/// está valendo, e escolher outro idioma desliga essa preferência; ligá-la fica em "Mais opções".
class LinhaDeIdioma extends StatelessWidget {
  const LinhaDeIdioma(this.qual, {super.key, this.titulo, this.aoSaber})
    : assert(
        qual == AccountPreferenceKey.preferredAudioLanguage || qual == AccountPreferenceKey.preferredSubtitleLanguage,
      );

  final AccountPreferenceKey qual;

  /// O nome da linha quando a tela já diz de que idioma se trata; sem ele, "Áudio" ou "Legenda".
  final String? titulo;

  /// Recebe o código do idioma guardado na conta, ao abrir e a cada mudança; vazio quando não há um.
  final ValueChanged<String>? aoSaber;

  @override
  Widget build(BuildContext context) {
    final contas = context.select<AccountPreferencesController?, List<AccountPreferenceAccount>>(
      (c) => c?.accounts ?? const [],
    );
    final repositorio = context.read<AccountPreferencesController?>()?.repository;
    final alvos = [
      for (final conta in contas)
        if (repositorio?.capabilitiesFor(conta.target.ref).supports(qual) ?? false) conta.target,
    ];
    if (repositorio == null || alvos.isEmpty) {
      return qual == AccountPreferenceKey.preferredAudioLanguage ? const _AudioDoAparelho() : const SizedBox.shrink();
    }
    return _IdiomaDaConta(
      key: ValueKey(alvos.first.ref),
      qual: qual,
      alvos: alvos,
      repositorio: repositorio,
      titulo: titulo,
      aoSaber: aoSaber,
    );
  }
}

const _portugues = 'pt';

/// "Sem idioma escolhido": vazio, e não nulo, porque é assim que a conta guarda.
const _nenhum = '';

String _nomeDoIdioma(String codigo) => LanguageCodes.getLanguageName(codigo) ?? codigo;

/// Sem conta que guarde idioma, só resta a preferência deste aparelho.
class _AudioDoAparelho extends StatelessWidget {
  const _AudioDoAparelho();

  @override
  Widget build(BuildContext context) => SettingValueBuilder<bool>(
    pref: SettingsService.heisucaPreferPortugueseAudio,
    builder: (context, emPortugues, _) => LinhaQueAbre(
      titulo: 'Áudio',
      valor: emPortugues ? _nomeDoIdioma(_portugues) : cgflixOriginalAudioLabel,
      aoTocar: () async {
        final escolha = await escolherEmPainel<bool>(
          context,
          titulo: 'Áudio',
          atual: emPortugues,
          opcoes: [
            const OpcaoDoPainel(valor: false, titulo: cgflixOriginalAudioLabel),
            OpcaoDoPainel(valor: true, titulo: _nomeDoIdioma(_portugues), detalhe: 'Sempre que houver uma faixa.'),
          ],
        );
        if (escolha == null) return;
        await SettingsService.instance.write(SettingsService.heisucaPreferPortugueseAudio, escolha.valor);
      },
    ),
  );
}

class _IdiomaDaConta extends StatefulWidget {
  const _IdiomaDaConta({
    super.key,
    required this.qual,
    required this.alvos,
    required this.repositorio,
    required this.titulo,
    required this.aoSaber,
  });

  final AccountPreferenceKey qual;

  /// As contas que guardam este idioma; o valor à vista é o da primeira.
  final List<AccountPreferenceTarget> alvos;
  final AccountPreferencesRepository repositorio;
  final String? titulo;
  final ValueChanged<String>? aoSaber;

  @override
  State<_IdiomaDaConta> createState() => _IdiomaDaContaState();
}

class _IdiomaDaContaState extends State<_IdiomaDaConta> {
  StreamSubscription<Object?>? _mudancas;
  AccountPreferences? _guardadas;
  bool _ocupada = false;

  bool get _eAudio => widget.qual == AccountPreferenceKey.preferredAudioLanguage;
  String get _titulo => _eAudio ? 'Áudio' : 'Legenda';
  String get _semIdioma => _eAudio ? cgflixOriginalAudioLabel : t.accountPreferences.noPreference;

  @override
  void initState() {
    super.initState();
    _mudancas = widget.repositorio.changes.listen((_) => _ler());
    _guardadas = widget.repositorio.cached(widget.alvos.first.ref);
    if (_guardadas case final guardadas?) {
      // Depois do quadro: quem escuta refaz a própria tela, e esta ainda está sendo montada.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.aoSaber?.call(_codigo(guardadas));
      });
    } else {
      _ler();
    }
  }

  @override
  void dispose() {
    unawaited(_mudancas?.cancel());
    super.dispose();
  }

  Future<void> _ler() async {
    try {
      final lidas = await widget.repositorio.load(widget.alvos.first.ref);
      if (!mounted) return;
      setState(() => _guardadas = lidas);
      widget.aoSaber?.call(_codigo(lidas));
    } catch (_) {
      // Sem rede a linha fica sem valor; o toque tenta de novo e aí, sim, avisa.
    }
  }

  String _codigo(AccountPreferences guardadas) =>
      (_eAudio ? guardadas.preferredAudioLanguageCode1 : guardadas.preferredSubtitleLanguageCode1) ?? _nenhum;

  Future<void> _tocar() async {
    if (_ocupada) return;
    if (widget.alvos.length > 1) {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => AccountPreferencesScreen(targets: widget.alvos)));
      return;
    }
    _ocupada = true;
    try {
      if (_guardadas == null) await _ler();
      if (!mounted) return;
      final guardadas = _guardadas;
      if (guardadas == null) {
        showErrorSnackBar(context, 'Não deu para falar com o servidor. Confira a internet e tente de novo.');
        return;
      }
      await _escolher(_codigo(guardadas));
    } finally {
      _ocupada = false;
    }
  }

  Future<void> _escolher(String naConta) async {
    final ajustes = SettingsService.instance;
    final noAparelho = _eAudio && ajustes.read(SettingsService.heisucaPreferPortugueseAudio);
    final atual = noAparelho ? _portugues : naConta;
    final escolha = await escolherEmPainel<String>(
      context,
      titulo: _titulo,
      atual: atual,
      opcoes: [
        OpcaoDoPainel(valor: _nenhum, titulo: _semIdioma),
        ...cgflixCommonLanguagesFirst([
          for (final idioma in LanguageCodes.getAllLanguages()) OpcaoDoPainel(valor: idioma.code, titulo: idioma.name),
        ], (o) => o.valor),
      ],
    );
    if (escolha == null || !mounted) return;
    final codigo = escolha.valor;
    try {
      if (codigo != naConta) {
        await widget.repositorio.update(
          widget.alvos.first.ref,
          AccountPreferencesPatch.of(widget.qual, codigo == _nenhum ? null : codigo),
        );
      }
      if (noAparelho && codigo != _portugues) {
        await ajustes.write(SettingsService.heisucaPreferPortugueseAudio, false);
      }
    } catch (_) {
      if (mounted) showErrorSnackBar(context, 'Não deu para guardar o idioma na sua conta. Tente de novo.');
    }
  }

  @override
  Widget build(BuildContext context) => SettingValueBuilder<bool>(
    pref: SettingsService.heisucaPreferPortugueseAudio,
    builder: (context, noAparelho, _) {
      final guardadas = _guardadas;
      final codigo = _eAudio && noAparelho ? _portugues : (guardadas == null ? null : _codigo(guardadas));
      return LinhaQueAbre(
        titulo: widget.titulo ?? _titulo,
        valor: codigo == null ? null : (codigo == _nenhum ? _semIdioma : _nomeDoIdioma(codigo)),
        aoTocar: _tocar,
      );
    },
  );
}
