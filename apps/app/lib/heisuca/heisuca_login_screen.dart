import '../cgflix/cgflix_login_checks.dart';
import '../focus/focusable_text_field.dart';
import 'heisuca_motion.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../cgflix/cgflix_palette.dart';
import '../media/media_backend.dart';
import '../widgets/backend_badge.dart';
import '../exceptions/media_server_exceptions.dart';
import '../media/media_browser_dialect.dart';
import '../navigation/profile_session_screen.dart';
import '../profiles/active_profile_binder.dart';
import '../profiles/active_profile_provider.dart';
import '../profiles/profile.dart';
import '../profiles/profile_connection.dart';
import '../screens/settings/add_jellyfin_screen.dart';
import '../screens/settings/connection_persistence.dart';
import '../services/jellyfin_auth_header.dart';
import '../services/jellyfin_auth_service.dart';
import '../services/jellyfin_endpoint_discovery.dart';
import '../services/storage_service.dart';
import '../utils/app_logger.dart';
import '../utils/device_identity.dart';
import '../utils/navigation_transitions.dart';
import '../utils/platform_detector.dart';
import 'heisuca_add_plex_screen.dart';
import 'heisuca_design_system.dart';
import 'heisuca_logo.dart';
import 'heisuca_theme.dart';
import 'widgets/heisuca_server_status.dart';
import '../design/componentes/botao.dart';
import '../design/forma.dart';
import '../design/tema.dart';
import '../design/tipo.dart';
import '../features/fundo_tingido.dart';
import '../features/tema_da_v2.dart';

/// O que fazer com o código da Conexão Rápida.
///
/// Quem autoriza é o celular, em "Autorizar aparelho". No computador o texto segue o de antes.
/// Na TV não há linha em branco: com a letra do sistema em 130% ela empurra o "Cancelar" para fora.
String heisucaPassosDaConexaoRapida() {
  const autorizar =
      '2. Toque na sua foto e em "Autorizar aparelho"\n'
      '3. Digite o código acima\n';
  const navegador = 'Também vale pelo Jellyfin no navegador, em Quick Connect.';
  if (PlatformDetector.isTV()) return '1. No celular em que você já entrou, abra o Heisuca\n$autorizar$navegador';
  if (PlatformDetector.isDesktopOS()) {
    return '1. No seu computador ou celular, abra o Jellyfin no navegador\n'
        '2. Vá em Configurações > Conexão Rápida\n'
        '3. Digite o código acima para autorizar';
  }
  return '1. Em outro celular que já entrou, abra o Heisuca\n$autorizar\n$navegador';
}

/// Tela de Conexão e Login Heisuca Flagship 2026.
/// Conexão Rápida (Quick Connect), 3 campos limpos, autenticação direta no Jellyfin
/// e acesso discreto a outras fontes e servidores locais/nuvem.
class HeisucaLoginScreen extends StatefulWidget {
  const HeisucaLoginScreen({super.key, this.onLoginSuccess, this.initialServerUrl = ''});

  final VoidCallback? onLoginSuccess;
  final String initialServerUrl;

  @override
  State<HeisucaLoginScreen> createState() => _HeisucaLoginScreenState();
}

class _HeisucaLoginScreenState extends State<HeisucaLoginScreen> {
  late final TextEditingController _serverController;
  late final TextEditingController _userController;
  late final TextEditingController _passwordController;
  bool _obscurePassword = true;

  /// Largura máxima do formulário em tela larga (tablet, TV).
  static const double _larguraMaxima = 480;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _serverController = TextEditingController(text: widget.initialServerUrl);
    _userController = TextEditingController();
    _passwordController = TextEditingController();
    _serverController.addListener(_limparErroAoDigitar);
  }

  /// Aviso velho (endereço faltando, erro de login) some assim que a pessoa mexe no endereço.
  void _limparErroAoDigitar() {
    if (_errorMessage != null && mounted) setState(() => _errorMessage = null);
  }

  @override
  void dispose() {
    _serverController.removeListener(_limparErroAoDigitar);
    _serverController.dispose();
    _userController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signInDirect() async {
    if (_isLoading) return;

    final rawUrl = _serverController.text.trim();
    if (rawUrl.isEmpty) {
      setState(() => _errorMessage = 'Por favor, informe o endereço do servidor.');
      unawaited(HapticFeedback.vibrate());
      return;
    }

    var serverUrl = rawUrl;
    if (!serverUrl.startsWith('http://') && !serverUrl.startsWith('https://')) {
      serverUrl = 'https://$serverUrl';
    }

    if (cgflixIsCleartextRefused(serverUrl)) {
      setState(() => _errorMessage = cgflixHttpsRequiredMessage);
      unawaited(HapticFeedback.vibrate());
      return;
    }

    final username = _userController.text.trim();
    if (username.isEmpty) {
      setState(() => _errorMessage = 'Por favor, informe o seu nome de usuário.');
      unawaited(HapticFeedback.vibrate());
      return;
    }

    final password = _passwordController.text;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // 1. Resolver versão e identidade do aparelho
      final clientVersion = await resolveJellyfinClientVersion();
      final identity = await DeviceIdentityService.resolve();
      final auth = JellyfinConnectionAuthService(
        clientName: jellyfinClientName(identity),
        clientVersion: clientVersion,
        deviceName: jellyfinDeviceName(identity),
        dialect: MediaBrowserDialect.jellyfin,
      );

      // 2. Descobrir e validar endpoint
      final candidates = JellyfinEndpointDiscovery.buildUserInputCandidates([
        serverUrl,
      ], dialect: MediaBrowserDialect.jellyfin);
      if (candidates.probeBaseUrls.isEmpty) {
        throw const MediaServerUrlException('Endereço do servidor inválido.');
      }

      final endpoint = await auth.raceEndpoints(
        candidates.probeBaseUrls,
        baseUrlsToPersist: candidates.explicitBaseUrls,
        baseUrlValidationGroups: candidates.validationBaseUrlGroups,
      );

      // 3. Autenticação direta no servidor
      final storage = await StorageService.getInstance();
      final deviceId = await storage.getOrCreateClientIdentifier();

      final connection = await auth.authenticateByName(
        baseUrl: endpoint.activeBaseUrl,
        baseUrls: endpoint.baseUrls,
        username: username,
        password: password,
        deviceId: deviceId,
        serverInfo: endpoint.serverInfo,
      );

      if (!mounted) return;

      // 4. Vincular ou criar perfil ativo e persistir conexão
      final activeProvider = context.read<ActiveProfileProvider>();
      await activeProvider.initialize();

      Profile? boundProfile = activeProvider.active;
      Profile? firstRunProfile;
      if (boundProfile == null && activeProvider.profiles.isEmpty) {
        final now = DateTime.now();
        firstRunProfile = Profile.local(
          id: 'local-${const Uuid().v4()}',
          displayName: connection.userName.isNotEmpty ? connection.userName : connection.serverName,
          sortOrder: now.millisecondsSinceEpoch,
          createdAt: now,
        );
        boundProfile = firstRunProfile;
      } else {
        boundProfile ??= activeProvider.profiles.first;
      }

      if (!mounted) return;
      await persistAndBindConnection(
        context: context,
        connection: connection,
        bindToProfile: ProfileConnection(
          profileId: boundProfile.id,
          connectionId: connection.id,
          userToken: connection.accessToken,
          userIdentifier: connection.userId,
          tokenAcquiredAt: DateTime.now(),
        ),
        firstRunProfile: firstRunProfile,
      );

      if (!mounted) return;
      if (boundProfile.id == activeProvider.activeId) {
        await context.read<ActiveProfileBinder>().rebindIfActive(boundProfile.id);
      }

      if (!mounted) return;

      // 5. Transição suave direto para o app sem telas legadas
      // O Android oferece guardar servidor, usuário e senha no preenchimento automático.
      TextInput.finishAutofillContext();
      unawaited(HapticFeedback.mediumImpact());
      if (widget.onLoginSuccess != null) {
        widget.onLoginSuccess!();
      } else {
        await Navigator.of(
          context,
        ).pushAndRemoveUntil(fadeRoute(const ProfileSessionScreen(initialPromptHandled: true)), (route) => false);
      }
    } catch (e, st) {
      appLogger.e('HeisucaLoginScreen login failed', error: e, stackTrace: st);
      if (!mounted) return;
      String message = 'Não foi possível conectar ao servidor.';
      if (e is MediaServerAuthException) {
        message = e.display ?? 'Usuário ou senha incorretos.';
      } else if (e is MediaServerUrlException) {
        message = e.display ?? 'Servidor não encontrado. Verifique o endereço digitado.';
      } else {
        message = 'Erro ao conectar: ${e.toString().replaceAll('Exception:', '').trim()}';
      }
      setState(() {
        _isLoading = false;
        _errorMessage = message;
      });
      unawaited(HapticFeedback.vibrate());
    }
  }

  void _showQuickConnectModal() {
    HapticFeedback.lightImpact();
    var serverUrl = _serverController.text.trim();
    if (serverUrl.isEmpty || serverUrl == 'https://') serverUrl = widget.initialServerUrl.trim();
    // Player neutro (Caio, 21/10; regra do fork): nenhum servidor embutido. Sem endereço, pede.
    if (serverUrl.isEmpty || serverUrl == 'https://') {
      setState(() => _errorMessage = 'Digite o endereço do servidor para usar a conexão rápida.');
      return;
    }
    if (!serverUrl.startsWith('http://') && !serverUrl.startsWith('https://')) {
      serverUrl = 'https://$serverUrl';
    }

    if (cgflixIsCleartextRefused(serverUrl)) {
      setState(() => _errorMessage = cgflixHttpsRequiredMessage);
      return;
    }

    final palette = context.cgflix;
    if (_errorMessage != null) setState(() => _errorMessage = null);

    showModalBottomSheet<void>(
      sheetAnimationStyle: HeisucaMotion.sheetStyle(context),
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.surface,
      barrierColor: Theme.of(context).colorScheme.scrim.withValues(alpha: .75),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28.0))),
      builder: (ctx) => _HeisucaQuickConnectModal(serverUrl: serverUrl),
    );
  }

  void _showSourcesBottomSheet() {
    HapticFeedback.lightImpact();
    final palette = context.cgflix;

    final sheetBg = palette.surface;
    final handleColor = palette.divider;
    final titleColor = palette.text;
    final subtitleColor = palette.textOn(palette.surface, preferred: palette.textMuted);

    showModalBottomSheet<void>(
      sheetAnimationStyle: HeisucaMotion.sheetStyle(context),
      context: context,
      isScrollControlled: true,
      backgroundColor: sheetBg,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28.0))),
      builder: (ctx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 48.0,
                    height: 5.0,
                    decoration: BoxDecoration(color: handleColor, borderRadius: BorderRadius.circular(2.5)),
                  ),
                ),
                const SizedBox(height: 20.0),
                Text(
                  'Adicionar Fontes e Servidores',
                  style: TextStyle(
                    fontFamily: HeisucaTheme.fonteTitulo,
                    fontSize: 20.0,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 6.0),
                Text(
                  'Conecte suas contas de streaming, pastas locais ou outros servidores.',
                  style: TextStyle(fontFamily: HeisucaTheme.fonteTexto, fontSize: 14.0, color: subtitleColor),
                ),
                const SizedBox(height: 20.0),
                _SourceTile(
                  brandColor: const Color(0xFFE5A00D),
                  leading: const BackendBadge(backend: MediaBackend.plex, size: 26.0, color: Color(0xFFE5A00D)),
                  title: 'Conta Plex',
                  subtitle: 'Acesse servidores locais ou compartilhados via Plex PIN ou QR Code',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => HeisucaAddPlexScreen(onLoginSuccess: widget.onLoginSuccess)),
                    );
                  },
                ),
                const SizedBox(height: 12.0),
                _SourceTile(
                  brandColor: const Color(0xFF00A4DC),
                  leading: const BackendBadge(backend: MediaBackend.jellyfin, size: 26.0, color: Color(0xFF00A4DC)),
                  title: 'Servidor Jellyfin',
                  subtitle: 'Streaming direto de alta fidelidade via Jellyfin Server',
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() {
                      _serverController.text = '';
                    });
                  },
                ),
                const SizedBox(height: 12.0),
                _SourceTile(
                  brandColor: const Color(0xFF52B54B),
                  leading: const BackendBadge(backend: MediaBackend.emby, size: 26.0, color: Color(0xFF52B54B)),
                  title: 'Servidor Emby',
                  subtitle: 'Conectar a uma biblioteca ou servidor de mídia Emby',
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() {
                      _serverController.text = '';
                    });
                  },
                ),
                const SizedBox(height: 12.0),
                _SourceTile(
                  brandColor: palette.textMuted,
                  leading: Icon(
                    Icons.folder_shared_rounded,
                    color: palette.textOn(palette.surface, preferred: palette.textMuted),
                    size: 24.0,
                  ),
                  title: 'Pasta de Rede Local (SMB / Samba)',
                  subtitle: 'Em breve · ainda não reproduz por aqui',
                  onTap: null,
                ),
                const SizedBox(height: 12.0),
                _SourceTile(
                  brandColor: palette.textMuted,
                  leading: Icon(
                    Icons.cloud_queue_rounded,
                    color: palette.textOn(palette.surface, preferred: palette.textMuted),
                    size: 24.0,
                  ),
                  title: 'Servidor WebDAV',
                  subtitle: 'Em breve · ainda não reproduz por aqui',
                  onTap: null,
                ),
                const SizedBox(height: 12.0),
                _SourceTile(
                  brandColor: palette.textMuted,
                  leading: Icon(
                    Icons.sd_storage_rounded,
                    color: palette.textOn(palette.surface, preferred: palette.textMuted),
                    size: 24.0,
                  ),
                  title: 'Arquivos deste Dispositivo',
                  subtitle: 'Em breve · ainda não reproduz por aqui',
                  onTap: null,
                ),
                const SizedBox(height: 16.0),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => SobOTemaDaV2(
    // Sem pôster ainda: o fundo da V2 com o halo neutro do tema.
    child: FundoTingido(hash: null, child: Builder(builder: _corpo)),
  );

  Widget _corpo(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    final tv = PlatformDetector.isTV();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              physics: const HeisucaSpringPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                // Largura máxima de 480 pela margem, sem Center: a coluna precisa receber a altura mínima da tela
                // para o topo, o formulário e o rodapé se distribuírem.
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: ((constraints.maxWidth - _larguraMaxima) / 2).clamp(0, double.infinity),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Forma.espaco6, vertical: Forma.espaco4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Quick Connect no canto: entrar sem digitar a senha. No celular o botão diz o nome.
                        Align(
                          alignment: Alignment.centerRight,
                          child: PlatformDetector.isTvOrDesktopOS()
                              ? BotaoDeIcone(
                                  icone: Icons.qr_code_2_rounded,
                                  rotulo: 'Conexão Rápida',
                                  aoTocar: _isLoading ? null : _showQuickConnectModal,
                                )
                              : Tooltip(
                                  message: 'Conexão Rápida',
                                  excludeFromSemantics: true,
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: Forma.espaco4),
                                    child: Botao(
                                      tipo: TipoDeBotao.secundario,
                                      icone: Icons.qr_code_2_rounded,
                                      rotulo: 'Conexão Rápida',
                                      // Letra grande em tela estreita: o nome quebra, não encolhe nem é cortado.
                                      linhas: 2,
                                      aoTocar: _isLoading ? null : _showQuickConnectModal,
                                    ),
                                  ),
                                ),
                        ),

                        AutofillGroup(
                          // Sair sem entrar não oferece guardar o que foi digitado: só o login aceito oferece.
                          onDisposeAction: AutofillContextAction.cancel,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Center(child: HeisucaLogo(height: 52, comSlogan: true)),
                              const SizedBox(height: Forma.espaco6 + Forma.espaco4),

                              // Os rótulos ficam em maiúsculas: a bancada acha cada campo por eles.
                              const _InputLabel(label: 'SERVIDOR'),
                              const SizedBox(height: Forma.espaco2),
                              _GlassTextField(
                                key: const ValueKey('heisuca-login-server'),
                                controller: _serverController,
                                prefixIcon: Icons.dns_outlined,
                                hintText: 'https://seuservidor.com',
                                enabled: !_isLoading,
                                autofillHints: const [AutofillHints.url],
                                teclado: TextInputType.url,
                              ),
                              const SizedBox(height: Forma.espaco1),
                              HeisucaServerStatus(controller: _serverController),

                              const SizedBox(height: Forma.espaco4),

                              const _InputLabel(label: 'USUÁRIO'),
                              const SizedBox(height: Forma.espaco2),
                              _GlassTextField(
                                key: const ValueKey('heisuca-login-user'),
                                controller: _userController,
                                prefixIcon: Icons.person_outline_rounded,
                                hintText: 'Nome de usuário',
                                enabled: !_isLoading,
                                autofillHints: const [AutofillHints.username],
                              ),

                              const SizedBox(height: Forma.espaco4),

                              const _InputLabel(label: 'SENHA'),
                              const SizedBox(height: Forma.espaco2),
                              _GlassTextField(
                                key: const ValueKey('heisuca-login-password'),
                                controller: _passwordController,
                                prefixIcon: Icons.lock_outline_rounded,
                                hintText: 'Pode ficar em branco',
                                obscureText: _obscurePassword,
                                enabled: !_isLoading,
                                autofillHints: const [AutofillHints.password],
                                onSubmitted: (_) => _signInDirect(),
                                suffixIcon: IconButton(
                                  tooltip: _obscurePassword ? 'Mostrar senha' : 'Esconder senha',
                                  // Na TV o olho recebe foco pelo controle: o realce vem do tema da V2, visível
                                  // também no preto do Sumi.
                                  focusColor: tema.foco.withValues(alpha: 0.4),
                                  icon: Icon(
                                    _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                    color: tema.texto2,
                                    size: 20.0,
                                  ),
                                  onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                ),
                              ),

                              const SizedBox(height: Forma.espaco6),

                              if (_errorMessage != null) ...[
                                Semantics(
                                  liveRegion: true,
                                  child: DecoratedBox(
                                    decoration: ShapeDecoration(
                                      color: tema.superficie,
                                      shape: Forma.superelipse(Forma.raioMedio, lado: BorderSide(color: tema.erro)),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(Forma.espaco3),
                                      child: Row(
                                        children: [
                                          Icon(Icons.error_outline_rounded, color: tema.erro, size: 20.0),
                                          const SizedBox(width: Forma.espaco3),
                                          Expanded(child: Text(_errorMessage!, style: Tipo.pequeno(tema))),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: Forma.espaco4),
                              ],

                              // O texto do botão também é o que a bancada procura.
                              Botao(
                                rotulo: _isLoading ? 'Iniciando sessão...' : 'Iniciar sessão',
                                expandido: true,
                                focoInicial: tv,
                                aoTocar: _isLoading ? null : () => unawaited(_signInDirect()),
                              ),
                            ],
                          ),
                        ),

                        Padding(
                          padding: const EdgeInsets.only(top: Forma.espaco6),
                          child: Center(
                            child: Botao(
                              rotulo: 'Outros servidores e pastas locais',
                              icone: Icons.add_circle_outline_rounded,
                              tipo: TipoDeBotao.discreto,
                              aoTocar: _isLoading ? null : _showSourcesBottomSheet,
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
}

class _InputLabel extends StatelessWidget {
  const _InputLabel({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    return Text(label, style: Tipo.legenda(tema).copyWith(letterSpacing: 0.8));
  }
}

class _GlassTextField extends StatelessWidget {
  const _GlassTextField({
    super.key,
    required this.controller,
    required this.prefixIcon,
    required this.hintText,
    this.obscureText = false,
    this.enabled = true,
    this.onSubmitted,
    this.suffixIcon,
    this.autofillHints,
    this.teclado,
  });

  final TextEditingController controller;
  final IconData prefixIcon;
  final String hintText;
  final bool obscureText;
  final bool enabled;
  final ValueChanged<String>? onSubmitted;
  final Widget? suffixIcon;

  /// O que o preenchimento automático do Android pode pôr aqui.
  final Iterable<String>? autofillHints;
  final TextInputType? teclado;

  @override
  Widget build(BuildContext context) {
    final tema = TemaHeisuca.de(context);
    OutlinedBorder borda(Color cor, [double largura = 1]) => Forma.superelipse(
      Forma.raioMedio,
      lado: BorderSide(color: cor, width: largura),
    );
    InputBorder contorno(Color cor, [double largura = 1]) => _BordaDeCampo(borda(cor, largura));
    return FocusableTextField(
      controller: controller,
      enabled: enabled,
      obscureText: obscureText,
      onSubmitted: onSubmitted,
      autofillHints: autofillHints,
      keyboardType: teclado,
      autocorrect: false,
      enableSuggestions: !obscureText && autofillHints?.contains(AutofillHints.url) != true,
      textInputAction: onSubmitted != null ? TextInputAction.done : TextInputAction.next,
      style: Tipo.texto(tema),
      decoration: InputDecoration(
        filled: true,
        fillColor: tema.superficie,
        border: contorno(tema.borda),
        enabledBorder: contorno(tema.borda),
        disabledBorder: contorno(tema.borda),
        focusedBorder: contorno(tema.foco, 2),
        contentPadding: const EdgeInsets.symmetric(horizontal: Forma.espaco4, vertical: Forma.espaco4),
        prefixIcon: Icon(prefixIcon, color: tema.texto2, size: 22),
        suffixIcon: suffixIcon,
        hintText: hintText,
        hintStyle: Tipo.texto(tema).copyWith(color: tema.texto2),
      ),
    );
  }
}

/// A borda do campo em superelipse, no lugar do retângulo arredondado do Material.
class _BordaDeCampo extends InputBorder {
  const _BordaDeCampo(this.forma) : super(borderSide: BorderSide.none);
  final OutlinedBorder forma;

  @override
  _BordaDeCampo copyWith({BorderSide? borderSide}) => this;

  @override
  bool get isOutline => true;

  @override
  EdgeInsetsGeometry get dimensions => forma.dimensions;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      forma.getInnerPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      forma.getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) => forma.paint(canvas, rect, textDirection: textDirection);

  @override
  ShapeBorder scale(double t) => _BordaDeCampo(forma.scale(t) as OutlinedBorder);
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({
    required this.brandColor,
    required this.leading,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final Color brandColor;
  final Widget leading;
  final String title;
  final String subtitle;

  /// Nulo = ainda não implementado: aparece esmaecido com "Em breve" (nada de tela que finge conectar).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.cgflix;

    return Opacity(
      opacity: onTap == null ? .45 : 1,
      child: HeisucaSpringPressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16.0),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(18.0),
            border: Border.all(color: palette.divider, width: 1.2),
            boxShadow: palette.cardShadow,
          ),
          child: Row(
            children: [
              Container(
                width: 44.0,
                height: 44.0,
                decoration: BoxDecoration(
                  color: brandColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14.0),
                ),
                child: Center(child: leading),
              ),
              const SizedBox(width: 14.0),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: HeisucaTheme.fonteTitulo,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: palette.text,
                      ),
                    ),
                    const SizedBox(height: 2.0),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontFamily: HeisucaTheme.fonteTexto,
                        fontSize: 12.5,
                        color: palette.textOn(palette.surface, preferred: palette.textMuted),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: palette.textOn(palette.surface, preferred: palette.textMuted)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Modal do Quick Connect: inicia código e escuta aprovação na web
class _HeisucaQuickConnectModal extends StatefulWidget {
  const _HeisucaQuickConnectModal({required this.serverUrl});
  final String serverUrl;

  @override
  State<_HeisucaQuickConnectModal> createState() => _HeisucaQuickConnectModalState();
}

class _HeisucaQuickConnectModalState extends State<_HeisucaQuickConnectModal> {
  String? _code;
  String? _error;
  bool _isCancelled = false;

  @override
  void initState() {
    super.initState();
    unawaited(_startFlow());
  }

  @override
  void dispose() {
    _isCancelled = true;
    super.dispose();
  }

  Future<void> _startFlow() async {
    try {
      var targetUrl = widget.serverUrl.trim();
      if (targetUrl.isEmpty || targetUrl == 'https://') {
        throw StateError('Sem endereço do servidor');
      }
      if (!targetUrl.startsWith('http://') && !targetUrl.startsWith('https://')) {
        targetUrl = 'https://$targetUrl';
      }
      if (cgflixIsCleartextRefused(targetUrl)) {
        throw const MediaServerUrlException(cgflixHttpsRequiredMessage);
      }

      final clientVersion = await resolveJellyfinClientVersion();
      final identity = await DeviceIdentityService.resolve();
      final auth = JellyfinConnectionAuthService(
        clientName: jellyfinClientName(identity),
        clientVersion: clientVersion,
        deviceName: jellyfinDeviceName(identity),
        dialect: MediaBrowserDialect.jellyfin,
      );

      final candidates = JellyfinEndpointDiscovery.buildUserInputCandidates([
        targetUrl,
      ], dialect: MediaBrowserDialect.jellyfin);
      if (candidates.probeBaseUrls.isEmpty) {
        throw const MediaServerUrlException('Endereço do servidor inválido.');
      }

      final endpoint = await auth.raceEndpoints(
        candidates.probeBaseUrls,
        baseUrlsToPersist: candidates.explicitBaseUrls,
        baseUrlValidationGroups: candidates.validationBaseUrlGroups,
      );

      final storage = await StorageService.getInstance();
      final deviceId = await storage.getOrCreateClientIdentifier();

      final init = await auth.initiateQuickConnect(baseUrl: endpoint.activeBaseUrl, deviceId: deviceId);

      if (_isCancelled || !mounted) return;
      setState(() => _code = init.code);

      final connection = await auth.authenticateByQuickConnect(
        baseUrl: endpoint.activeBaseUrl,
        baseUrls: endpoint.baseUrls,
        secret: init.secret,
        deviceId: deviceId,
        serverInfo: endpoint.serverInfo,
        shouldCancel: () => _isCancelled,
      );

      if (_isCancelled || !mounted) return;
      if (connection == null) {
        setState(() => _error = 'O código expirou. Feche e tente novamente.');
        return;
      }

      final activeProvider = context.read<ActiveProfileProvider>();
      await activeProvider.initialize();

      Profile? boundProfile = activeProvider.active;
      Profile? firstRunProfile;
      if (boundProfile == null && activeProvider.profiles.isEmpty) {
        final now = DateTime.now();
        firstRunProfile = Profile.local(
          id: 'local-${const Uuid().v4()}',
          displayName: connection.userName.isNotEmpty ? connection.userName : connection.serverName,
          sortOrder: now.millisecondsSinceEpoch,
          createdAt: now,
        );
        boundProfile = firstRunProfile;
      } else {
        boundProfile ??= activeProvider.profiles.first;
      }

      if (!mounted) return;
      await persistAndBindConnection(
        context: context,
        connection: connection,
        bindToProfile: ProfileConnection(
          profileId: boundProfile.id,
          connectionId: connection.id,
          userToken: connection.accessToken,
          userIdentifier: connection.userId,
          tokenAcquiredAt: DateTime.now(),
        ),
        firstRunProfile: firstRunProfile,
      );

      if (!mounted) return;
      if (boundProfile.id == activeProvider.activeId) {
        await context.read<ActiveProfileBinder>().rebindIfActive(boundProfile.id);
      }

      if (!mounted) return;
      Navigator.of(context).pop();
      await Navigator.of(
        context,
      ).pushAndRemoveUntil(fadeRoute(const ProfileSessionScreen(initialPromptHandled: true)), (route) => false);
    } catch (e, st) {
      appLogger.e('Quick Connect falhou', error: e, stackTrace: st);
      if (!mounted || _isCancelled) return;
      setState(() => _error = 'Não foi possível iniciar o Quick Connect.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.cgflix;

    final accent = palette.accent;
    final text = palette.text;
    final text2 = palette.textOn(palette.surface, preferred: palette.textMuted);
    final cardBg = palette.surface;
    final handleColor = palette.divider;

    final formattedCode = _code != null && _code!.length == 6
        ? '${_code!.substring(0, 3)} ${_code!.substring(3)}'
        : _code;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48.0,
              height: 5.0,
              decoration: BoxDecoration(color: handleColor, borderRadius: BorderRadius.circular(2.5)),
            ),
            const SizedBox(height: 24.0),
            Text(
              'Conexão Rápida Heisuca',
              style: TextStyle(
                fontFamily: HeisucaTheme.fonteTitulo,
                fontSize: 20.0,
                fontWeight: FontWeight.w700,
                color: text,
              ),
            ),
            const SizedBox(height: 8.0),
            Text(
              'Acesse sua conta sem precisar digitar sua senha.',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: HeisucaTheme.fonteTexto, fontSize: 14.0, color: text2),
            ),
            const SizedBox(height: 28.0),
            if (_error != null) ...[
              Text(
                _error!,
                style: TextStyle(
                  color: palette.textOn(palette.surface, preferred: palette.danger),
                  fontSize: 14.0,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12.0),
              TextButton.icon(
                onPressed: () {
                  setState(() {
                    _error = null;
                    _code = null;
                  });
                  unawaited(_startFlow());
                },
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Tentar novamente'),
              ),
              const SizedBox(height: 16.0),
            ] else if (_code == null) ...[
              Center(
                child: SizedBox(
                  width: 32.0,
                  height: 32.0,
                  child: CircularProgressIndicator(color: accent, strokeWidth: 2.8),
                ),
              ),
              const SizedBox(height: 16.0),
              Text('Gerando código de conexão...', style: TextStyle(color: text2, fontSize: 13.5)),
            ] else ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 28.0, vertical: 16.0),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(20.0),
                  border: Border.all(color: accent.withValues(alpha: 0.5), width: 1.5),
                ),
                child: Text(
                  formattedCode!,
                  style: TextStyle(
                    fontFamily: HeisucaTheme.fonteTitulo,
                    fontSize: 34.0,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 6.0,
                    color: accent,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 20.0),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Text(
                  heisucaPassosDaConexaoRapida(),
                  style: TextStyle(
                    fontFamily: HeisucaTheme.fonteTexto,
                    fontSize: 13.5,
                    height: 1.5,
                    color: palette.textOn(palette.surface),
                  ),
                ),
              ),
              const SizedBox(height: 24.0),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 14.0,
                    height: 14.0,
                    child: CircularProgressIndicator(strokeWidth: 2.0, color: accent),
                  ),
                  const SizedBox(width: 10.0),
                  Text('Aguardando aprovação...', style: TextStyle(fontSize: 13.0, color: text2)),
                ],
              ),
            ],
            const SizedBox(height: 24.0),
            HeisucaSpringPressable(
              onTap: () {
                _isCancelled = true;
                Navigator.pop(context);
              },
              child: Container(
                height: 48.0,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.surfaceHigh,
                  borderRadius: BorderRadius.circular(14.0),
                  border: Border.all(color: palette.divider, width: 1.2),
                ),
                child: Text(
                  'Cancelar',
                  style: TextStyle(
                    fontFamily: HeisucaTheme.fonteTitulo,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: text2,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12.0),
          ],
        ),
      ),
    );
  }
}
