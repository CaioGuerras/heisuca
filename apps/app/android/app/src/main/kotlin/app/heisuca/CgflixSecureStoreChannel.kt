package app.heisuca

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * CGFLIX (Etapa 1E): armazenamento seguro pequeno para o cookie de sessão do Seerr.
 * O valor é cifrado com AES-GCM por uma chave do Android Keystore (não sai do aparelho e não
 * entra em backup) e só o texto cifrado vai para um SharedPreferences próprio. Sem dependência
 * nova. As operações rodam numa thread própria; a resposta volta na principal.
 */
internal object CgflixSecureStoreChannel {
  private const val TAG = "CgflixSecureStore"
  private const val CHANNEL = "br.com.docaio.cgflix/secure_store"
  private const val KEY_ALIAS = "cgflix_secure_store_v1"
  private const val PREFS = "cgflix_secure_store"

  private val worker = Executors.newSingleThreadExecutor()

  fun register(messenger: BinaryMessenger, context: Context) {
    val appContext = context.applicationContext
    val main = Handler(Looper.getMainLooper())
    MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
      val key = call.argument<String>("key")
      if (key.isNullOrEmpty()) {
        result.error("bad_args", "key is required", null)
        return@setMethodCallHandler
      }
      if (call.method !in setOf("read", "write", "delete", "deletePrefix")) {
        result.notImplemented()
        return@setMethodCallHandler
      }
      worker.execute {
        try {
          val value =
            when (call.method) {
              "read" -> read(appContext, key)
              "write" -> write(appContext, key, call.argument<String>("value") ?: "")
              "deletePrefix" -> deletePrefix(appContext, key) // aqui "key" é o prefixo
              else -> prefs(appContext).edit().remove(key).apply()
            }
          main.post { result.success(value as? String) }
        } catch (e: Exception) {
          // Nunca loga o valor: só o tipo do erro.
          Log.w(TAG, "falhou: ${call.method} (${e.javaClass.simpleName})")
          main.post { result.error("secure_store", e.javaClass.simpleName, null) }
        }
      }
    }
  }

  private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

  private fun write(context: Context, key: String, value: String) {
    prefs(context).edit().putString(key, KeystoreCipher.seal(KEY_ALIAS, value)).apply()
  }

  /** Logout: apaga toda chave que começa com [prefix] (as sessões do Seerr), sem tocar nas outras. */
  private fun deletePrefix(context: Context, prefix: String) {
    val store = prefs(context)
    val editor = store.edit()
    store.all.keys.filter { it.startsWith(prefix) }.forEach { editor.remove(it) }
    editor.apply()
  }

  private fun read(context: Context, key: String): String? {
    val stored = prefs(context).getString(key, null) ?: return null
    return try {
      KeystoreCipher.open(KEY_ALIAS, stored)
    } catch (e: Exception) {
      // Chave trocada (app reinstalado, Keystore limpo): o valor se perdeu; o app entra de novo.
      Log.w(TAG, "valor ilegível, apagando (${e.javaClass.simpleName})")
      prefs(context).edit().remove(key).apply()
      null
    }
  }
}
