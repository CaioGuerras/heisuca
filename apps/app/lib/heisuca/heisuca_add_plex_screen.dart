import '../cgflix/cgflix_palette.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../connection/connection_registry.dart';
import '../connection/plex_account_setup.dart';
import '../exceptions/media_server_exceptions.dart';
import '../navigation/profile_session_screen.dart';
import '../profiles/active_profile_binder.dart';
import '../profiles/active_profile_provider.dart';
import '../profiles/plex_home_service.dart';
import '../profiles/profile_connection_registry.dart';
import '../profiles/profile_selection_policy.dart';
import '../providers/account_preferences_controller.dart';
import '../screens/auth/plex_pin_auth_flow.dart';
import '../screens/auth_screen.dart';
import '../screens/profile/profile_switch_screen.dart';
import '../services/plex_auth_service.dart';
import '../services/settings_service.dart';
import '../services/storage_service.dart';
import '../utils/app_logger.dart';
import '../utils/error_message_utils.dart';
import '../utils/navigation_transitions.dart';
import '../utils/platform_detector.dart';
import 'heisuca_theme.dart';

typedef CadastrarContaPlex =
    Future<PlexAccountRegistration> Function({
      required String token,
      required ConnectionRegistry connections,
      required ProfileConnectionRegistry profileConnections,
      required StorageService storage,
      required PlexHomeService plexHome,
    });

/// Tela de conexão com servidores Plex via PIN / QR Code do Heisuca.
class HeisucaAddPlexScreen extends StatefulWidget {
  const HeisucaAddPlexScreen({
    super.key,
    this.onLoginSuccess,
    this.cadastrar = registerPlexAccountFromToken,
    this.criarServico,
  });

  final VoidCallback? onLoginSuccess;

  /// Troca do login autorizado pela conta com seus servidores. Os testes põem outra.
  final CadastrarContaPlex cadastrar;

  /// Serviço do PIN. Os testes põem outro.
  final Future<PlexAuthService> Function()? criarServico;

  @override
  State<HeisucaAddPlexScreen> createState() => _HeisucaAddPlexScreenState();
}

class _HeisucaAddPlexScreenState extends State<HeisucaAddPlexScreen> {
  /// Na volta do navegador o Android pode levar alguns segundos para achar o
  /// plex.tv de novo.
  static const _esperasDaRede = [Duration(seconds: 1), Duration(seconds: 2), Duration(seconds: 4)];

  bool _isLoading = false;
  String? _errorMessage;

  /// Login já autorizado que ainda não virou conta: tentar de novo não pede outro.
  String? _loginAutorizado;

  /// Repete só a falha de conexão, que volta na hora. O tempo esgotado já fez a
  /// pessoa esperar, então fica para o botão. A TV mantém a tentativa única.
  Future<PlexAccountRegistration> _comNovaTentativa(Future<PlexAccountRegistration> Function() cadastrar) async {
    final esperas = PlatformDetector.isTV() ? const <Duration>[] : _esperasDaRede;
    for (final espera in esperas) {
      try {
        return await cadastrar();
      } on MediaServerHttpException catch (e) {
        if (e.type != MediaServerHttpErrorType.connectionError) rethrow;
        appLogger.w('Plex fora de alcance na volta do login; nova tentativa em ${espera.inSeconds} s');
        await Future<void>.delayed(espera);
        if (!mounted) rethrow;
      }
    }
    return cadastrar();
  }

  static bool _loginRecusado(Object erro) =>
      erro is MediaServerAuthException ||
      (erro is MediaServerHttpException && (erro.statusCode == 401 || erro.statusCode == 403));

  void _mostrarFalha(Object erro, String token) {
    final String mensagem;
    String? autorizado;
    if (PlatformDetector.isTV()) {
      mensagem = 'Falha ao conectar com o Plex: ${erro.toString().replaceAll('Exception:', '').trim()}';
    } else if (_loginRecusado(erro)) {
      mensagem = 'O Plex recusou este login. Entre outra vez.';
    } else {
      mensagem =
          'Seu login foi aceito, mas a conexão com o Plex falhou: ${localizedErrorReason(erro)}. '
          'Confira a internet e tente de novo.';
      autorizado = token;
    }
    setState(() {
      _isLoading = false;
      _errorMessage = mensagem;
      _loginAutorizado = autorizado;
    });
  }

  Future<void> _handleTokenReceived(String token) async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _loginAutorizado = null;
    });

    try {
      final connRegistry = context.read<ConnectionRegistry>();
      final pcRegistry = context.read<ProfileConnectionRegistry>();
      final plexHome = context.read<PlexHomeService>();
      final storage = await StorageService.getInstance();

      final registration = await _comNovaTentativa(
        () => widget.cadastrar(
          token: token,
          connections: connRegistry,
          profileConnections: pcRegistry,
          storage: storage,
          plexHome: plexHome,
        ),
      );

      final connection = registration.connection;
      if (connection.servers.isEmpty) {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _errorMessage = 'Nenhum servidor Plex encontrado para esta conta (${registration.username}).';
        });
        unawaited(HapticFeedback.vibrate());
        return;
      }

      if (!mounted) return;
      final activeProfiles = context.read<ActiveProfileProvider>();
      await activeProfiles.initialize();

      final profile = initialPlexHomeProfileFromCache(plexHome, connection);
      if (profile != null) {
        await activeProfiles.activate(profile);
      } else {
        await activeProfiles.clearActiveProfile();
      }

      if (!mounted) return;
      context.read<ActiveProfileBinder>().start();

      final settings = await SettingsService.getInstance();
      if (!mounted) return;

      final promptHandled = shouldPromptForInitialProfileSelection(
        activeProfile: activeProfiles.active,
        hasProfiles: activeProfiles.profiles.isNotEmpty,
        accountHasHomeUsers: plexHome.current[connection.id]?.isNotEmpty == true,
        requireProfileSelectionOnOpen: activeProfiles.requiresSelectionOnOpen(settings),
      );

      if (promptHandled || activeProfiles.active == null) {
        final selected = await Navigator.of(
          context,
        ).push<bool>(MaterialPageRoute(builder: (_) => const ProfileSwitchScreen(requireSelection: true)));
        if (!mounted) return;
        if (selected != true || activeProfiles.active == null) {
          setState(() {
            _isLoading = false;
          });
          return;
        }
      }

      await context.read<AccountPreferencesController>().ensureActiveLoaded();

      if (!mounted) return;
      unawaited(HapticFeedback.mediumImpact());
      if (widget.onLoginSuccess != null) {
        widget.onLoginSuccess!();
      } else {
        await Navigator.of(
          context,
        ).pushAndRemoveUntil(fadeRoute(const ProfileSessionScreen(initialPromptHandled: true)), (route) => false);
      }
    } catch (e, st) {
      appLogger.e('Erro ao autenticar conta Plex', error: e, stackTrace: st);
      if (!mounted) return;
      _mostrarFalha(e, token);
      unawaited(HapticFeedback.vibrate());
    }
  }

  Widget _botao({required String texto, required IconData icone, required bool cheio, required VoidCallback? aoTocar}) {
    final cores = context.cgflix;
    final tv = PlatformDetector.isTV();
    final icon = Icon(icone, size: 20.0);
    final label = Text(
      texto,
      style: const TextStyle(fontFamily: HeisucaTheme.fonteTexto, fontSize: 15.0, fontWeight: FontWeight.w600),
    );
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.0));
    return SizedBox(
      height: 50.0,
      child: cheio
          ? ElevatedButton.icon(
              onPressed: aoTocar,
              icon: icon,
              label: label,
              style: ElevatedButton.styleFrom(
                backgroundColor: tv ? cores.accent : cores.action,
                foregroundColor: tv ? Colors.white : cores.onAction,
                elevation: 0,
                shape: forma,
              ),
            )
          : OutlinedButton.icon(
              onPressed: aoTocar,
              icon: icon,
              label: label,
              style: OutlinedButton.styleFrom(
                foregroundColor: cores.text,
                side: BorderSide(color: cores.divider, width: 1.2),
                shape: forma,
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.cgflix.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Conectar Servidor Plex',
          style: TextStyle(
            fontFamily: HeisucaTheme.fonteTitulo,
            fontSize: 18.0,
            fontWeight: FontWeight.w700,
            color: context.cgflix.text,
          ),
        ),
        iconTheme: IconThemeData(color: context.cgflix.text),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12.0),
              Container(
                padding: const EdgeInsets.all(22.0),
                decoration: BoxDecoration(
                  color: context.cgflix.surface,
                  borderRadius: BorderRadius.circular(24.0),
                  border: Border.all(color: context.cgflix.divider, width: 1.4),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 56.0,
                      height: 56.0,
                      decoration: BoxDecoration(
                        color: context.cgflix.accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16.0),
                      ),
                      child: Icon(Icons.movie_filter_rounded, color: context.cgflix.accent, size: 32.0),
                    ),
                    const SizedBox(height: 16.0),
                    Text(
                      'Autenticação Plex',
                      style: TextStyle(
                        fontFamily: HeisucaTheme.fonteTitulo,
                        fontSize: 20.0,
                        fontWeight: FontWeight.w700,
                        color: context.cgflix.text,
                      ),
                    ),
                    const SizedBox(height: 8.0),
                    Text(
                      'Entre com sua conta do Plex para sincronizar seus servidores, bibliotecas e perfis.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: HeisucaTheme.fonteTexto,
                        fontSize: 14.0,
                        color: context.cgflix.textMuted,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 24.0),
                    if (_isLoading) ...[
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 24.0),
                        child: Column(
                          children: [
                            SizedBox(
                              width: 32.0,
                              height: 32.0,
                              child: CircularProgressIndicator(
                                strokeWidth: 3.0,
                                valueColor: AlwaysStoppedAnimation<Color>(context.cgflix.accent),
                              ),
                            ),
                            SizedBox(height: 16.0),
                            Text(
                              'Conectando servidores...',
                              style: TextStyle(
                                fontFamily: HeisucaTheme.fonteTexto,
                                fontSize: 14.0,
                                color: context.cgflix.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      PlexPinAuthFlow(
                        onTokenReceived: _handleTokenReceived,
                        autoStartQrOnTV: false,
                        serviceFactory: widget.criarServico,
                        initialButtonsBuilder: (ctx, startBrowser, startQr, busy) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Com o login já aceito, o destaque é do "Tentar de novo".
                              _botao(
                                texto: 'Entrar pelo Navegador',
                                icone: Icons.open_in_browser_rounded,
                                cheio: _loginAutorizado == null,
                                aoTocar: busy ? null : startBrowser,
                              ),
                              const SizedBox(height: 12.0),
                              _botao(
                                texto: 'Exibir Código QR',
                                icone: Icons.qr_code_rounded,
                                cheio: false,
                                aoTocar: busy ? null : startQr,
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 16.0),
                      Container(
                        padding: const EdgeInsets.all(12.0),
                        decoration: BoxDecoration(
                          color: context.cgflix.surfaceHigh,
                          borderRadius: BorderRadius.circular(12.0),
                          border: Border.all(color: context.cgflix.danger.withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.error_outline_rounded, color: context.cgflix.danger, size: 20.0),
                            const SizedBox(width: 10.0),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: TextStyle(
                                  fontFamily: HeisucaTheme.fonteTexto,
                                  fontSize: 13.0,
                                  color: context.cgflix.text,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (_loginAutorizado case final login?) ...[
                      const SizedBox(height: 12.0),
                      SizedBox(
                        width: double.infinity,
                        child: _botao(
                          texto: 'Tentar de novo',
                          icone: Icons.refresh_rounded,
                          cheio: true,
                          aoTocar: () => unawaited(_handleTokenReceived(login)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
