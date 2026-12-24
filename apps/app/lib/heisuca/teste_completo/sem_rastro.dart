/// Enquanto o teste completo roda, o que o app toca não conta como assistido: nada vai ao servidor nem fica na
/// fila para enviar depois, e o histórico do aparelho não muda.
///
/// Só o teste completo do celular liga isto. Na TV e no app publicado fica sempre desligado.
abstract final class SemRastro {
  static bool _ativo = false;

  static bool get ativo => _ativo;

  static void ligar() => _ativo = true;

  static void desligar() => _ativo = false;
}
