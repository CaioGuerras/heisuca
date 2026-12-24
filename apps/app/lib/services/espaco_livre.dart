import 'package:flutter/services.dart';

import 'download_storage_service.dart';

const _canal = MethodChannel('app.heisuca/device');

/// Espaço que ainda cabe na pasta dos baixados, em bytes.
///
/// `null` quando não dá para saber: pasta escolhida pelo seletor do Android (SAF),
/// outra plataforma ou recusa do sistema. Quem mostra o número esconde a parte que falta.
Future<int?> espacoLivreParaBaixar() async {
  try {
    final pasta = DownloadStorageService.instance;
    if (pasta.isUsingSaf) return null;
    return await espacoLivreEm((await pasta.getDownloadsDirectory()).path);
  } catch (_) {
    return null;
  }
}

Future<int?> espacoLivreEm(String caminho) async {
  try {
    final bytes = await _canal.invokeMethod<int>('getFreeSpaceBytes', caminho);
    return bytes != null && bytes >= 0 ? bytes : null;
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}
