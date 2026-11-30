import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../media/media_backend.dart';
import '../../services/jellyfin_client.dart';
import '../../utils/platform_detector.dart';

const _buildUrl = String.fromEnvironment('HEISUCA_AVISOS_URL');
const _buildHosts = String.fromEnvironment('HEISUCA_AVISOS_SERVIDORES');

/// A autorização depende da fonte ativa; o token nunca vai para um host de outra fonte.
class AvisosSession {
  final String profileId, serverId, userId, baseUrl, token;
  const AvisosSession({
    required this.profileId,
    required this.serverId,
    required this.userId,
    required this.baseUrl,
    required this.token,
  });
  String get owner => jsonEncode([profileId, serverId, userId, baseUrl]);
}

class AvisosFailure implements Exception {
  final bool permissionDenied;
  const AvisosFailure({this.permissionDenied = false});
}

class AvisosService extends ChangeNotifier {
  static final instance = AvisosService();
  final MethodChannel channel;
  final http.Client _http;
  final String url, hosts;
  final bool Function() isAndroid, isTV;
  AvisosService({
    this.channel = const MethodChannel('app.heisuca/avisos'),
    http.Client? client,
    this.url = _buildUrl,
    this.hosts = _buildHosts,
    bool Function()? isAndroid,
    bool Function()? isTV,
  }) : _http = client ?? http.Client(),
       isAndroid = isAndroid ?? (() => Platform.isAndroid),
       isTV = isTV ?? PlatformDetector.isTV;

  AvisosSession? _session;
  bool _bound = false;
  bool _boundVisible = false;
  int _generation = 0;
  Future<void> _tail = Future.value();
  bool enabled = false;
  bool busy = false;

  /// Uma resposta de outra sessão não pode abrir uma ficha, mesmo ao voltar à mesma conta.
  int get sessionRevision => _generation;

  static bool available({
    required bool android,
    required bool tv,
    required String url,
    required String hosts,
    required String? serverUrl,
  }) {
    final target = Uri.tryParse(url);
    final source = Uri.tryParse(serverUrl ?? '');
    return android &&
        !tv &&
        target != null &&
        target.scheme == 'https' &&
        target.host.isNotEmpty &&
        target.userInfo.isEmpty &&
        !target.hasQuery &&
        !target.hasFragment &&
        source != null &&
        source.scheme == 'https' &&
        source.userInfo.isEmpty &&
        source.host.isNotEmpty &&
        hosts.split(',').map((h) => h.trim().toLowerCase()).contains(source.host.toLowerCase());
  }

  bool get visible =>
      _session != null &&
      available(android: isAndroid(), tv: isTV(), url: url, hosts: hosts, serverUrl: _session!.baseUrl);
  String get _base => url.endsWith('/') ? url : '$url/';

  /// Chamado pela seleção de fonte, inclusive após reconexão. Uma queda de rede não troca a identidade.
  void bindClient(String? profileId, String? serverId, Object? client) {
    if (client is JellyfinClient && client.backend == MediaBackend.jellyfin && profileId != null && serverId != null) {
      final c = client.connection;
      bind(
        AvisosSession(
          profileId: profileId,
          serverId: serverId,
          userId: c.userId,
          baseUrl: c.baseUrl,
          token: c.accessToken,
        ),
      );
    } else if (!_bound || _session?.profileId != profileId || _session?.serverId != serverId || client != null) {
      bind(null);
    }
  }

  void bind(AvisosSession? session) {
    final previous = _session;
    _session = session;
    final visibility = visible;
    final credentialsChanged = previous?.owner == session?.owner && previous?.token != session?.token;
    if (_bound && previous?.owner == session?.owner && !credentialsChanged && _boundVisible == visibility) return;
    _bound = true;
    _boundVisible = visibility;
    final generation = ++_generation;
    enabled = false;
    if (!isAndroid()) return;
    unawaited(
      _serialize(() async {
        if (generation != _generation) return;
        var state = await channel.invokeMapMethod<String, dynamic>('estado');
        if (generation != _generation) return;
        if (state?['ligado'] == true && (state?['owner'] != session?.owner || !visible || credentialsChanged)) {
          await channel.invokeMethod<void>('desligar');
          state = null;
        }
        if (generation != _generation) return;
        enabled = visible && state?['ligado'] == true && state?['owner'] == session?.owner;
        notifyListeners();
      }).catchError((Object _) {}),
    );
  }

  /// Invalida antes de desmontar a conta; o nativo ainda tem o token antigo para a tentativa de desligar.
  Future<void> endSession() {
    _bound = true;
    _session = null;
    ++_generation;
    enabled = false;
    if (!isAndroid()) return Future.value();
    // Desliga já, inclusive enquanto o POST de ativação aguarda a rede. A fila ainda
    // espera esta tentativa antes de aceitar um novo registro da próxima conta.
    final stopping = channel.invokeMethod<void>('desligar').catchError((Object _) {});
    return _serialize(() => stopping);
  }

  Future<void> refresh() => _serialize(() async {
    if (!isAndroid()) return;
    final state = await channel.invokeMapMethod<String, dynamic>('estado');
    if (state?['ligado'] == true && (!visible || state?['owner'] != _session?.owner)) {
      await channel.invokeMethod<void>('desligar');
    }
    enabled = visible && state?['ligado'] == true && state?['owner'] == _session?.owner;
    notifyListeners();
  });

  Future<void> _serialize(Future<void> Function() operation) {
    final next = _tail.then((_) => operation());
    _tail = next.catchError((Object _) {});
    return next;
  }

  Future<Map<String, dynamic>> _register(AvisosSession session, String aparelho, bool ligado) async {
    final request = http.Request('POST', Uri.parse('${_base}app'))
      ..followRedirects = false
      ..headers.addAll({'X-Emby-Token': session.token, 'Content-Type': 'application/json'})
      ..body = jsonEncode({'ligado': ligado, 'aparelho': aparelho});
    final response = await _http.send(request).then(http.Response.fromStream).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) throw const AvisosFailure();
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (data['ok'] != true) throw const AvisosFailure();
    return data;
  }

  Future<void> setEnabled(bool value) async {
    if (busy) return;
    busy = true;
    if (!value) enabled = false;
    notifyListeners();
    try {
      await _serialize(() async {
        if (!value) {
          await channel.invokeMethod<void>('desligar');
          return;
        }
        final session = _session;
        final generation = _generation;
        if (!visible || session == null || session.token.isEmpty) throw const AvisosFailure();
        bool current() => generation == _generation && visible;
        if (await channel.invokeMethod<bool>('pedirPermissao') != true) {
          throw const AvisosFailure(permissionDenied: true);
        }
        if (!current()) return;
        final state = await channel.invokeMapMethod<String, dynamic>('estado');
        final aparelho = state?['aparelho'] as String?;
        if (aparelho == null || !RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(aparelho)) throw const AvisosFailure();
        // Mesmo uma resposta perdida pode ter ativado o registro no servidor.
        var registered = true;
        try {
          final data = await _register(session, aparelho, true);
          final cursor = data['ultimo'];
          if (cursor is! int || cursor < 0) throw const AvisosFailure();
          if (!current()) return;
          await channel.invokeMethod<void>('ligar', {
            'url': _base,
            'token': session.token,
            'aparelho': aparelho,
            'cursor': cursor,
            'owner': session.owner,
          });
          if (!current()) {
            await channel.invokeMethod<void>('desligar');
            return;
          }
          enabled = true;
          registered = false;
        } finally {
          if (registered) {
            // Registro aceito com tela/conta já trocada, ou falha nativa: desfaz no servidor.
            try {
              await _register(session, aparelho, false);
            } catch (_) {
              /* Tentativa sem impedir a troca. */
            }
          }
        }
      });
    } on AvisosFailure {
      enabled = false;
      rethrow;
    } catch (_) {
      enabled = false;
      throw const AvisosFailure();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Links de outra conta/fonte não podem abrir conteúdo na sessão atual.
  String? itemFromLink(String link) {
    final uri = Uri.tryParse(link);
    if (uri?.scheme != 'heisuca' ||
        uri?.host != 'aviso' ||
        !visible ||
        uri?.queryParameters['owner'] != _session?.owner) {
      return null;
    }
    final item = uri?.queryParameters['item'];
    return item == null || item.isEmpty ? null : item;
  }
}
