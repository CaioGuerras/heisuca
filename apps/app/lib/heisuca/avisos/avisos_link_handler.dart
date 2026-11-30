import 'dart:async';

import 'package:flutter/foundation.dart';

import 'avisos_service.dart';

/// Retém o toque enquanto o perfil e sua fonte carregam. A ficha só abre na
/// sessão que recebeu o aviso, sem iniciar a reprodução automaticamente.
class AvisosLinkHandler<T> {
  AvisosLinkHandler({
    required this.service,
    required this.readiness,
    required this.ready,
    required this.load,
    required this.open,
  }) {
    service.addListener(_drain);
    readiness.addListener(_drain);
  }

  final AvisosService service;
  final Listenable readiness;
  final bool Function() ready;
  final Future<T?> Function(String itemId) load;
  final void Function(T item) open;
  String? _pending;
  int _tap = 0;
  bool _disposed = false;

  void handle(String link) {
    if (_disposed) return;
    _pending = link;
    _tap++;
    _drain();
  }

  void _drain() {
    final link = _pending;
    if (_disposed || link == null || !ready()) return;
    _pending = null;
    final itemId = service.itemFromLink(link);
    if (itemId == null) return;
    final revision = service.sessionRevision;
    final tap = _tap;
    unawaited(() async {
      try {
        final item = await load(itemId);
        if (!_disposed &&
            item != null &&
            tap == _tap &&
            revision == service.sessionRevision &&
            ready() &&
            service.itemFromLink(link) == itemId) {
          open(item);
        }
      } catch (_) {
        // Título removido ou rede indisponível: o toque ainda abre o app.
      }
    }());
  }

  void dispose() {
    _disposed = true;
    _pending = null;
    service.removeListener(_drain);
    readiness.removeListener(_drain);
  }
}
