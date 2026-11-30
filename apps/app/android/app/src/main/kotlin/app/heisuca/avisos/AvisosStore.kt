package app.heisuca.avisos

import android.content.Context
import androidx.work.*
import app.heisuca.KeystoreCipher
import java.util.UUID
import java.util.concurrent.TimeUnit

/** Estado exclusivo dos avisos. O token nunca é persistido em texto aberto. */
internal class AvisosStore(val context: Context) {
  companion object {
    val lock = Any()
    const val WORK = "heisuca_avisos"
  }
  private val prefs = context.getSharedPreferences(WORK, Context.MODE_PRIVATE)
  data class Session(val url: String, val token: String, val aparelho: String, val owner: String, val cursor: Long,
                     val revision: String)
  fun aparelho(): String = synchronized(lock) {
    prefs.getString("aparelho", null) ?: UUID.randomUUID().toString().also {
      check(prefs.edit().putString("aparelho", it).commit())
    }
  }
  fun owner(): String? = synchronized(lock) {
    if (prefs.getBoolean("ligado", false)) prefs.getString("owner", null) else null
  }
  fun read(): Session? = synchronized(lock) {
    if (owner() == null) return@synchronized null
    Session(prefs.getString("url", "")!!,
      KeystoreCipher.open("heisuca_avisos_v1", prefs.getString("token", "")!!), aparelho(), owner()!!,
      prefs.getLong("cursor", 0), prefs.getString("revision", "")!!)
  }
  fun enable(url: String, token: String, owner: String, cursor: Long) = synchronized(lock) {
    check(prefs.edit().putBoolean("ligado", true).putString("url", url)
      .putString("token", KeystoreCipher.seal("heisuca_avisos_v1", token)).putString("owner", owner)
      .putLong("cursor", cursor).putString("revision", UUID.randomUUID().toString()).commit())
    schedule()
  }
  fun current(session: Session) = prefs.getBoolean("ligado", false) &&
    prefs.getString("revision", null) == session.revision && prefs.getLong("cursor", 0) == session.cursor
  fun advance(cursor: Long) {
    check(prefs.edit().putLong("cursor", maxOf(cursor, prefs.getLong("cursor", 0))).commit())
  }
  fun disable() = synchronized(lock) {
    // Preserva somente o identificador da instalação.
    val id = aparelho()
    check(prefs.edit().clear().putString("aparelho", id).commit())
    WorkManager.getInstance(context).cancelUniqueWork(WORK)
    val notifications = context.getSystemService(android.app.NotificationManager::class.java)
    notifications.activeNotifications.filter { it.tag?.startsWith("avisos:") == true }
      .forEach { notifications.cancel(it.tag, it.id) }
    Unit
  }
  /** Primeiro desliga localmente; a tentativa remota nunca reativa nem impede desligar. */
  fun unregister(http: AvisosHttp = AvisosNetwork, sessionReader: () -> Session? = { read() }) {
    val previous = synchronized(lock) {
      val snapshot = runCatching { sessionReader() }.getOrNull()
      disable()
      snapshot
    }
    if (previous != null) runCatching {
      http.request(previous.url + "app", previous.token,
        org.json.JSONObject().put("ligado", false).put("aparelho", previous.aparelho).toString())
    }
  }
  fun schedule() {
    val work = PeriodicWorkRequestBuilder<AvisosWorker>(15, TimeUnit.MINUTES)
      .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()).build()
    // WorkManager persiste o agendamento e restaura após reinício/atualização.
    WorkManager.getInstance(context).enqueueUniquePeriodicWork(WORK, ExistingPeriodicWorkPolicy.KEEP, work).result.get()
  }
}
