package app.heisuca.avisos

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import app.heisuca.MainActivity
import app.heisuca.R
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

class AvisosWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
  override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
    poll(applicationContext)
    Result.success() // Rede/401 aguardam a próxima janela, sem retry agressivo.
  }
  companion object {
    const val CHANNEL = "heisuca_novidades"
    private data class Aviso(val id: Long, val tag: String, val title: String, val body: String, val item: String)
    internal fun permitted(context: Context): Boolean =
      (Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
        PackageManager.PERMISSION_GRANTED) && NotificationManagerCompat.from(context).areNotificationsEnabled() &&
        (Build.VERSION.SDK_INT < 26 || context.getSystemService(NotificationManager::class.java)
          .getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE)

    internal fun createChannel(context: Context) {
      if (Build.VERSION.SDK_INT >= 26) context.getSystemService(NotificationManager::class.java)
        .createNotificationChannel(NotificationChannel(CHANNEL, "Novidades", NotificationManager.IMPORTANCE_DEFAULT))
    }

    /** Cliente e sessão injetáveis para testar a mesma rodada executada pelo worker. */
    internal fun poll(context: Context, http: AvisosHttp = AvisosNetwork,
                      sessionReader: () -> AvisosStore.Session? = { AvisosStore(context).read() }) {
      try {
        val store = AvisosStore(context)
        val session = sessionReader() ?: return
        if (!permitted(context)) return
        val response = http.request(session.url + "caixa?depois=${session.cursor}&aparelho=${session.aparelho}", session.token, null)
        synchronized(AvisosStore.lock) {
          if (!store.current(session)) return
          if (response.status == 404) { store.disable(); return }
          if (response.status != 200 || !permitted(context)) return
          val json = JSONObject(response.body)
          val ultimo = json.getLong("ultimo")
          require(ultimo >= session.cursor)
          val array = json.getJSONArray("avisos")
          val avisos = (0 until array.length()).map { array.getJSONObject(it) }
            .filter { it.getLong("id") > session.cursor }.distinctBy { it.getLong("id") }
            .map {
              val id = it.getLong("id")
              require(id <= ultimo)
              Aviso(id, it.optString("tag").ifBlank { "aviso_$id" }, it.getString("titulo"),
                it.getString("corpo"), it.optString("item"))
            }.sortedBy { it.id }
          avisos.take(5).forEach { aviso ->
            post(context, session, "item:${aviso.tag}", aviso.title, aviso.body, aviso.item)
          }
          if (avisos.size > 5) post(context, session, "resumo", "${avisos.size - 5} novidades no Heisuca",
            "Abra o Heisuca para conferir.", "")
          // Só confirma após todas as postagens; revogação durante a rodada conserva o cursor.
          if (permitted(context)) store.advance(ultimo)
        }
      } catch (_: Exception) {
        // Sem token, URL ou conteúdo nos logs. A próxima janela tenta novamente.
      }
    }
    private fun post(context: Context, session: AvisosStore.Session, tag: String, title: String, body: String, item: String) {
      check(permitted(context))
      val intent = Intent(context, MainActivity::class.java).setAction("app.heisuca.AVISO.$tag").addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
      // O transporte Watch Next retém o link até o Flutter estar pronto (frio e quente).
      if (item.isNotBlank()) intent.data = Uri.Builder().scheme("heisuca").authority("aviso")
        .appendQueryParameter("owner", session.owner).appendQueryParameter("item", item).build()
      val pending = PendingIntent.getActivity(context, tag.hashCode(), intent,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
      val notification = NotificationCompat.Builder(context, CHANNEL)
        .setSmallIcon(R.drawable.ic_stat_heisuca).setColor(ContextCompat.getColor(context, R.color.heisuca_notification))
        .setContentTitle(title).setContentText(body).setStyle(NotificationCompat.BigTextStyle().bigText(body))
        .setContentIntent(pending).setAutoCancel(true).build()
      // A tag inteira evita colisões de hash entre títulos diferentes.
      NotificationManagerCompat.from(context).notify("avisos:$tag", tag.hashCode(), notification)
    }
  }
}
