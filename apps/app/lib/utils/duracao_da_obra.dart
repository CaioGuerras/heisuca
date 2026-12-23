/// Duração para ler de relance: "24 min", "2 h", "1 h 45 min". Menos de um minuto, `null`.
///
/// Um formato só no app: a ficha, o Início e o player mostram a mesma obra com o mesmo texto.
String? duracaoDe(int? ms) {
  if (ms == null || ms < Duration.millisecondsPerMinute) return null;
  final minutos = ms ~/ Duration.millisecondsPerMinute;
  if (minutos < 60) return '$minutos min';
  final horas = minutos ~/ 60;
  final resto = minutos % 60;
  return resto == 0 ? '$horas h' : '$horas h $resto min';
}
