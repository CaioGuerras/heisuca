import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() async {
  final pasta = Directory(Platform.environment['HEISUCA_BANCADA_EVIDENCIAS']!);
  await pasta.create(recursive: true);
  await integrationDriver(
    timeout: const Duration(minutes: 20),
    writeResponseOnFailure: true,
    responseDataCallback: (data) async =>
        File('${pasta.path}/resultado-teste.json').writeAsString(const JsonEncoder.withIndent('  ').convert(data)),
  );
}
