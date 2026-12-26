// CGFLIX: consultas da Início direto no Jellyfin. É um `part` do jellyfin_client.dart
// (gancho de 1 linha lá) para usar o HTTP e o mapeamento do cliente sem mexer neles.
part of '../../services/jellyfin_client.dart';

extension CgflixJellyfinQueries on JellyfinClient {
  /// Usuário dono da sessão (para separar o cache do aparelho por conta).
  String get cgflixUserId => connection.userId;

  /// `GET /Items` com os campos que os cartões e a prévia usam. [params] vence os padrões.
  /// Devolve o JSON cru (vai para o cache do aparelho); [cgflixMapItems] converte.
  Future<List<Map<String, dynamic>>> cgflixFetchRawItems(Map<String, String> params, {Duration? timeout}) async {
    final query = <String, dynamic>{
      'UserId': connection.userId,
      'Recursive': 'true',
      'Fields': '$_hubRowFields,Genres,ChildCount,RecursiveItemCount',
      'EnableUserData': 'true',
      ...jellyfinImageQueryParameters,
      ...params,
    };
    final response = await _http.get('/Items', queryParameters: query, timeout: timeout ?? const Duration(seconds: 12));
    throwIfHttpError(response);
    return _itemsArray(response.data);
  }

  /// Mesma rota Items/Latest do site, sem transformar novidades em gêneros.
  Future<List<Map<String, dynamic>>> cgflixFetchLatestRaw(String libraryId) async {
    final response = await _http.get('/Items/Latest', queryParameters: {
      'UserId': connection.userId, 'ParentId': libraryId, 'Limit': '20',
      'Fields': '$_hubRowFields,Genres', ...jellyfinImageQueryParameters,
    }, timeout: const Duration(seconds: 12));
    throwIfHttpError(response);
    final data = response.data;
    return data is List ? data.whereType<Map<String, dynamic>>().toList() : _itemsArray(data);
  }

  /// Continuar assistindo + Próximos episódios só da biblioteca [libraryId] (Etapa 1E). Usa as
  /// mesmas consultas do upstream (`Resume` e `/Shows/NextUp` com `ParentId`) e a mesma junção.
  Future<List<MediaItem>> cgflixFetchContinueWatchingIn(String libraryId, {int count = 20}) async {
    var libraries = _loadedLibraryViews;
    if (libraries == null) {
      libraries = await _fetchLibraries();
      _loadedLibraryViews ??= libraries;
    }
    final library = libraries.where((l) => l.id == libraryId).firstOrNull;
    if (library == null) return const [];
    final rows = await _continueWatchingRows(count: count, library: library);
    return _mergeContinueWatchingAndNextUp(resume: rows.resume, nextUp: rows.nextUp, limit: count);
  }

  /// Retrospectiva do ano (cgf-retrospectiva --publicar no servidor): `CustomPrefs` das
  /// DisplayPreferences "retrospectiva" (client "heisuca") da própria conta, ano -> JSON.
  /// O Jellyfin só deixa cada pessoa ler as dela.
  Future<Map<String, Object?>> cgflixFetchRetrospectiva() async {
    final response = await _http.get(
      MediaBrowserPaths.displayPreferences('retrospectiva'),
      queryParameters: {'userId': connection.userId, 'client': 'heisuca'},
      timeout: const Duration(seconds: 12),
    );
    throwIfHttpError(response);
    final data = response.data;
    final prefs = data is Map ? data['CustomPrefs'] : null;
    return prefs is Map ? {for (final e in prefs.entries) '${e.key}': e.value} : const {};
  }

  /// Endereço em uso do servidor (Etapa 1E: o Seerr é procurado ao lado dele).
  String get cgflixBaseUrl => _http.baseUrl;

  /// Aprova um código do Quick Connect com o token da própria pessoa (Etapa 1E: entrada
  /// automática nos Pedidos, sem tela de login). Falso: a resposta veio, mas não é a do servidor.
  Future<bool> cgflixAuthorizeQuickConnect(String code) async {
    final response = await _http.post(
      '/QuickConnect/Authorize',
      queryParameters: {'code': code, 'userId': connection.userId},
      timeout: const Duration(seconds: 10),
    );
    throwIfHttpError(response);
    return response.data == true;
  }

  /// A Conexão Rápida está ligada neste servidor? Ele responde só `true` ou `false`; outra coisa é página de
  /// Wi-Fi com login ou de proxy.
  Future<bool> cgflixQuickConnectLigado() async {
    final response = await _http.get('/QuickConnect/Enabled', timeout: const Duration(seconds: 8));
    throwIfHttpError(response);
    return switch (response.data) {
      final bool ligada => ligada,
      _ => throw const FormatException('A resposta não é a da Conexão Rápida'),
    };
  }

  List<MediaItem> cgflixMapItems(Iterable<Map<String, dynamic>> raw) => _mapItems(raw);

  /// Gêneros de filmes e séries do usuário (já vêm em português do servidor).
  /// Com [parentId], só os da biblioteca (chip ativo na Início).
  Future<List<Map<String, dynamic>>> cgflixFetchRawGenres({String? parentId, String? itemTypes}) async {
    final response = await _http.get(
      '/Genres',
      queryParameters: {
        'UserId': connection.userId,
        'IncludeItemTypes': itemTypes ?? 'Movie,Series',
        'ParentId': ?parentId,
        'Recursive': 'true',
        'SortBy': 'SortName',
        'Fields': 'ItemCounts',
        'EnableImages': 'false',
      },
      timeout: const Duration(seconds: 12),
    );
    throwIfHttpError(response);
    return _itemsArray(response.data);
  }

  /// JSON servido pelo próprio servidor do CGFLIX (ex.: `/cgflix/emalta.json`). Aceita
  /// corpo já decodificado ou texto. Erros de rede/HTTP sobem para quem chamou.
  Future<Object?> cgflixGetJson(String path) async {
    final response = await _http.get(path, timeout: const Duration(seconds: 8), allowEndpointFailover: false);
    throwIfHttpError(response);
    final data = response.data;
    if (data is String) return data.trim().isEmpty ? null : jsonDecode(data);
    return data;
  }

  // -------------------------------------------------------------------------
  // Minha conta (1.5.0): a própria pessoa troca foto e senha, sem admin. Primeiro a rota nova
  // (`/UserImage`, `/Users/Password`, testadas pelo CGFLIX Lite no 10.11.11); se o servidor não
  // conhecer (404/405, Jellyfin antigo), a rota clássica `/Users/{id}/...`.

  /// Nome e etiqueta da foto (`PrimaryImageTag`) da pessoa logada, direto do servidor.
  Future<({String name, String? imageTag})> cgflixFetchMe() async {
    final response = await _http.get(paths.currentUser, timeout: const Duration(seconds: 10));
    throwIfHttpError(response);
    final data = response.data;
    if (data is! Map<String, dynamic>) return (name: connection.userName, imageTag: null);
    return (
      name: (data['Name'] as String?) ?? connection.userName,
      imageTag: JellyfinConnection.readPrimaryImageTag(data),
    );
  }

  /// Foto nova (JPEG já recortado), enviada em base64 como o Jellyfin espera.
  Future<void> cgflixUploadUserImage(List<int> jpeg) async {
    final body = base64Encode(jpeg);
    const headers = {'content-type': 'image/jpeg'};
    const timeout = Duration(seconds: 30);
    final uid = connection.userId;
    var response = await _http.post(
      '/UserImage',
      queryParameters: {'userId': uid},
      headers: headers,
      body: body,
      timeout: timeout,
    );
    if (_cgflixRouteMissing(response.statusCode)) {
      response = await _http.post(
        '/Users/${Uri.encodeComponent(uid)}/Images/Primary',
        headers: headers,
        body: body,
        timeout: timeout,
      );
    }
    throwIfHttpError(response);
    await checkHealth(); // atualiza a etiqueta da foto: o avatar do menu troca na hora
  }

  Future<void> cgflixDeleteUserImage() async {
    final uid = connection.userId;
    const timeout = Duration(seconds: 15);
    var response = await _http.delete('/UserImage', queryParameters: {'userId': uid}, timeout: timeout);
    if (_cgflixRouteMissing(response.statusCode)) {
      response = await _http.delete('/Users/${Uri.encodeComponent(uid)}/Images/Primary', timeout: timeout);
    }
    throwIfHttpError(response);
    await checkHealth();
  }

  /// Troca de senha. Devolve o código HTTP (204 = trocou; 401/403 = senha atual errada).
  /// O servidor derruba as OUTRAS sessões da pessoa; a deste aparelho continua valendo.
  Future<int> cgflixChangePassword({required String current, required String newPassword}) async {
    final uid = connection.userId;
    final body = {'CurrentPw': current, 'NewPw': newPassword, 'ResetPassword': false};
    const timeout = Duration(seconds: 15);
    var response = await _http.post('/Users/Password', queryParameters: {'userId': uid}, body: body, timeout: timeout);
    if (_cgflixRouteMissing(response.statusCode)) {
      response = await _http.post('/Users/${Uri.encodeComponent(uid)}/Password', body: body, timeout: timeout);
    }
    return response.statusCode;
  }

  static bool _cgflixRouteMissing(int status) => status == 404 || status == 405;

  /// Modo infantil (contrato do cgflix-kids, PLANO_MODO_MARYANNE M1): com o token desta sessão,
  /// o servidor cria/atualiza o usuário-sombra `<nome>-kids` filtrado por classificação e
  /// etiqueta infantil, e devolve a sessão dele. [teto]: "livre" ou "10".
  /// Erros: 401 token, 400 teto, 403 já é infantil, 409 nome ocupado, 429 limite, 404 sem o serviço.
  Future<({String token, String userId, String name})> cgflixActivateKids(String teto) async {
    final response = await _http.post('/__kids/ativar', body: {'teto': teto}, timeout: const Duration(seconds: 20));
    final data = response.data;
    if (response.statusCode != 200 || data is! Map) throw CgflixKidsException(response.statusCode);
    final token = data['token'], userId = data['usuarioId'], name = data['nome'];
    if (token is! String || userId is! String || token.isEmpty || userId.isEmpty) throw CgflixKidsException(response.statusCode);
    return (token: token, userId: userId, name: name is String && name.isNotEmpty ? name : 'kids');
  }
}

/// Falha ao ativar o modo infantil no servidor, com mensagem em português para a pessoa.
class CgflixKidsException implements Exception {
  const CgflixKidsException(this.status);
  final int status;
  String get message => switch (status) {
    401 => 'A sessão expirou. Entre de novo e tente outra vez.',
    403 => 'Este perfil já é infantil.',
    404 => 'Este servidor não oferece o modo infantil.',
    429 => 'Muitas tentativas. Espere alguns minutos.',
    _ => 'Não foi possível ativar o modo infantil agora (erro $status).',
  };
  @override
  String toString() => 'CgflixKidsException($status)';
}

