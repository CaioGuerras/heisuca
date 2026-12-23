import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../i18n/strings.g.dart';
import '../main.dart' show gitCommit;
import '../utils/app_logger.dart';
import '../utils/formatters.dart';
import '../utils/log_redaction_manager.dart';
import '../utils/platform_detector.dart';
import 'background_work_diagnostics_service.dart';
import 'device_performance.dart';
import 'diagnostic_text.dart';
import 'fluidez_da_tela.dart';
import 'playback_diagnostics.dart';
import 'startup_diagnostics.dart';
import 'video_decode_capabilities.dart';

/// Versão do app, aparelho, tela e decodificadores: o começo de todo diagnóstico.
Future<String> descreverAparelho({DeviceInfoPlugin? deviceInfo}) async {
  final packageInfo = await PackageInfo.fromPlatform();
  final plugin = deviceInfo ?? DeviceInfoPlugin();
  final buffer = StringBuffer();
  final commitSuffix = gitCommit.isNotEmpty ? ' ${gitCommit.substring(0, 7)}' : '';
  buffer.writeln('${t.app.title} v${packageInfo.version} (${packageInfo.buildNumber})$commitSuffix');

  if (Platform.isAndroid) {
    final info = await plugin.androidInfo;
    buffer.writeln('Android ${info.version.release} (API ${info.version.sdkInt})');
    buffer.writeln('${info.manufacturer} ${info.model}');
    if (PlatformDetector.isTV()) {
      final reasons = TvDetectionService.tvDetectionReasonsSync();
      final suffix = reasons.isEmpty ? '' : ' (${reasons.join(', ')})';
      buffer.writeln('TV mode: yes$suffix');
    }
    // Renderer + effects tier turn "did the reduced tier engage on this
    // device" into something answerable from any uploaded log (#1349).
    String renderer;
    try {
      renderer = await const MethodChannel('app.heisuca/theme').invokeMethod<String>('getRenderer') ?? 'unknown';
    } catch (_) {
      renderer = 'unknown';
    }
    buffer.writeln('Renderer: $renderer');
    // "Are downloads allowed to run in the background" is the single most
    // asked support question; answering it from the uploaded log turns a
    // four-message thread into one reply.
    final backgroundWork = BackgroundWorkDiagnosticsService.instance;
    await backgroundWork.refresh();
    buffer.writeln('Background: ${backgroundWork.describeSync()}');
  } else if (Platform.isIOS) {
    final info = await plugin.iosInfo;
    buffer.writeln('iOS ${info.systemVersion}');
    buffer.writeln(info.utsname.machine);
  } else if (Platform.isMacOS) {
    final info = await plugin.macOsInfo;
    buffer.writeln('macOS ${info.osRelease}');
    buffer.writeln(info.model);
  } else if (Platform.isLinux) {
    final info = await plugin.linuxInfo;
    buffer.writeln('Linux ${info.versionId ?? info.id}');
  }

  buffer.writeln('Effects: ${DevicePerformance.describeSync()}');
  buffer.writeln('Display: ${DevicePerformance.describeDisplay()}');
  buffer.writeln('Video decoders: ${VideoDecodeCapabilities.describeSync()}');
  return buffer.toString().trimRight();
}

String horaDoRegistro(DateTime time) {
  final hour = padNumber(time.hour, 2);
  final minute = padNumber(time.minute, 2);
  final second = padNumber(time.second, 2);
  final millisecond = padNumber(time.millisecond, 3);
  return '$hour:$minute:$second.$millisecond';
}

/// Os registros em texto, do mais antigo ao mais novo. [registros] vem na ordem do histórico: o mais novo primeiro.
String formatarRegistros(List<LogEntry> registros) => registros.reversed
    .map(
      (log) => [
        '[${horaDoRegistro(log.timestamp)}] [${log.level.name.toUpperCase()}] ${log.message}',
        if (log.error != null) 'Error: ${log.error}',
        if (log.stackTrace != null) 'Stack trace:\n${log.stackTrace}',
      ].join('\n'),
    )
    .join('\n');

/// O texto do botão "Enviar diagnóstico": aparelho, fluidez, reprodução e erros, sem nenhuma chave de acesso.
///
/// Dos registros só entram avisos e erros, que é o que a tela promete; os comuns podem citar o que a pessoa assistiu.
/// Só monta; quem manda é a pessoa. Os parâmetros existem para os testes: no app valem os do próprio aparelho.
Future<String> montarRelatorioDeDiagnostico({
  Future<String> Function()? aparelho,
  PlaybackDiagnosticStore? reproducao,
  FluidezDaTela? fluidez,
  List<LogEntry>? registros,
  int maxBytes = maxDiagnosticTextBytes,
}) async {
  String descricao;
  try {
    descricao = await (aparelho ?? descreverAparelho)();
  } catch (_) {
    descricao = 'Aparelho: não foi possível ler';
  }
  final cabecalho = [
    descricao,
    (fluidez ?? FluidezDaTela.instance).descrever(),
    ?StartupDiagnosticsStore.pending?.describe(),
  ].join('\n');
  final erros = [
    for (final registro in registros ?? MemoryLogOutput.getLogs())
      if (registro.level.value >= Level.warning.value) registro,
  ];
  // A reprodução fica com até um terço: os erros do app são o que mais explica um defeito.
  final amostras = await _fimDaReproducao(reproducao ?? PlaybackDiagnosticStore.instance, maxBytes ~/ 3);

  return constrainDiagnosticText(
    header: LogRedactionManager.redact(
      '$cabecalho\n---\n${amostras.isEmpty ? 'Reprodução: sem registro' : amostras}\n---\n',
    ),
    logs: LogRedactionManager.redact(formatarRegistros(erros)),
    maxBytes: maxBytes,
  );
}

/// As últimas linhas inteiras do registro de reprodução que cabem em [maxBytes].
Future<String> _fimDaReproducao(PlaybackDiagnosticStore registro, int maxBytes) async {
  try {
    await registro.flush();
    final arquivo = await registro.currentFile;
    // Logo depois da troca de arquivo o atual está quase vazio; o que falta está no anterior.
    final texto = [
      for (final parte in [File('${arquivo.parent.path}/playback.previous.jsonl'), arquivo])
        if (await parte.exists()) utf8.decode(await parte.readAsBytes(), allowMalformed: true),
    ].join();
    return constrainDiagnosticText(header: '', logs: texto, maxBytes: maxBytes).trimRight();
  } catch (_) {
    return '';
  }
}
