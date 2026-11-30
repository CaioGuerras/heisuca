package app.heisuca.avisos

import android.Manifest
import android.app.NotificationManager
import android.content.Context
import androidx.work.Configuration
import androidx.work.WorkInfo
import androidx.work.WorkManager
import androidx.work.testing.WorkManagerTestInitHelper
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [33])
class AvisosWorkerTest {
  private val context get() = RuntimeEnvironment.getApplication()
  private val manager get() = context.getSystemService(NotificationManager::class.java)
  private val prefs get() = context.getSharedPreferences(AvisosStore.WORK, Context.MODE_PRIVATE)
  private val session = AvisosStore.Session("https://avisos.example/", "token-falso", "instalacao_teste", "perfil", 10, "rodada")

  @Before fun setup() {
    WorkManagerTestInitHelper.initializeTestWorkManager(context,
      Configuration.Builder().setExecutor { it.run() }.build())
    prefs.edit().clear().putBoolean("ligado", true).putString("owner", session.owner)
      .putString("revision", session.revision).putString("aparelho", session.aparelho).putLong("cursor", 10).commit()
    shadowOf(context).grantPermissions(Manifest.permission.POST_NOTIFICATIONS)
    manager.cancelAll()
    AvisosWorker.createChannel(context)
  }
  private fun body(count: Int, tag: String? = null): String {
    val avisos = JSONArray()
    for (id in 11..(10 + count)) avisos.put(JSONObject().put("id", id).put("titulo", "Título $id")
      .put("corpo", "Chegou").put("tag", tag ?: "serie_$id").put("item", "item_$id"))
    return JSONObject().put("avisos", avisos).put("ultimo", 10 + count).toString()
  }
  private fun poll(status: Int = 200, body: String = body(1), reader: () -> AvisosStore.Session? = { session }) {
    AvisosWorker.poll(context, AvisosHttp { url, token, data ->
      assertTrue(url.contains("depois=10&aparelho=instalacao_teste"))
      assertEquals("token-falso", token)
      assertNull(data)
      AvisosResponse(status, body)
    }, reader)
  }
  @Test fun mostraEAvancaDepoisDePostar() {
    poll(body = body(2))
    assertEquals(2, manager.activeNotifications.size)
    assertEquals(12L, prefs.getLong("cursor", 0))
    val notice = manager.activeNotifications.single {
      it.notification.extras.getString("android.title") == "Título 11"
    }.notification
    assertEquals(AvisosWorker.CHANNEL, notice.channelId)
    assertEquals("heisuca", shadowOf(notice.contentIntent).savedIntent.data?.scheme)
    assertEquals("perfil", shadowOf(notice.contentIntent).savedIntent.data?.getQueryParameter("owner"))
    assertEquals("item_11", shadowOf(notice.contentIntent).savedIntent.data?.getQueryParameter("item"))
    assertEquals("app.heisuca.MainActivity", shadowOf(notice.contentIntent).savedIntent.component?.className)
    assertEquals(shadowOf(notice.contentIntent).savedIntent.dataString,
      app.heisuca.watchnext.WatchNextPlugin.handleIntent(shadowOf(notice.contentIntent).savedIntent))
    assertEquals(NotificationManager.IMPORTANCE_DEFAULT, manager.getNotificationChannel(AvisosWorker.CHANNEL).importance)
  }
  @Test fun ignoraRepetidos() {
    val json = JSONObject(body(2))
    json.getJSONArray("avisos").put(JSONObject().put("id", 10))
    json.getJSONArray("avisos").put(json.getJSONArray("avisos").getJSONObject(0))
    poll(body = json.toString())
    assertEquals(2, manager.activeNotifications.size)
  }
  @Test fun cincoMaisResumo() {
    poll(body = body(9))
    assertEquals(6, manager.activeNotifications.size)
    assertTrue(manager.activeNotifications.any {
      it.notification.extras.getString("android.title") == "4 novidades no Heisuca"
    })
    assertEquals(19L, prefs.getLong("cursor", 0))
  }
  @Test fun mesmaTagSubstitui() {
    poll(body = body(3, "mesma_serie"))
    assertEquals(1, manager.activeNotifications.size)
    assertEquals("Título 13", manager.activeNotifications.single().notification.extras.getString("android.title"))
  }
  @Test fun desligadoNoServidorCancelaTrabalho() {
    val store = AvisosStore(context)
    store.schedule()
    assertEquals(WorkInfo.State.ENQUEUED, WorkManager.getInstance(context).getWorkInfosForUniqueWork(AvisosStore.WORK).get().single().state)
    poll(status = 404)
    assertNull(store.owner())
    assertEquals(WorkInfo.State.CANCELLED, WorkManager.getInstance(context).getWorkInfosForUniqueWork(AvisosStore.WORK).get().single().state)
    assertEquals(session.aparelho, store.aparelho())
  }
  @Test fun naoAutorizadoMantemEstadoECursor() {
    poll(status = 401)
    assertEquals("perfil", AvisosStore(context).owner())
    assertEquals(10L, prefs.getLong("cursor", 0))
  }
  @Test fun semPermissaoNaoBuscaNemAvanca() {
    shadowOf(context).denyPermissions(Manifest.permission.POST_NOTIFICATIONS)
    AvisosWorker.poll(context, AvisosHttp { _, _, _ -> fail("Não deve buscar sem permissão"); error("HTTP inesperado") }, { session })
    assertEquals(0, manager.activeNotifications.size)
    assertEquals(10L, prefs.getLong("cursor", 0))
  }
  @Test fun redeFalhaConservaCursor() {
    AvisosWorker.poll(context, AvisosHttp { _, _, _ -> throw java.io.IOException() }, { session })
    assertEquals(10L, prefs.getLong("cursor", 0))
  }
  @Test fun respostaAntigaNaoNotificaOutraConta() {
    prefs.edit().putString("revision", "outra_conta").commit()
    poll()
    assertEquals(0, manager.activeNotifications.size)
    assertEquals(10L, prefs.getLong("cursor", 0))
  }
  @Test fun keepNaoDuplicaTrabalho() {
    AvisosStore(context).schedule()
    AvisosStore(context).schedule()
    assertEquals(1, WorkManager.getInstance(context).getWorkInfosForUniqueWork(AvisosStore.WORK).get().count { !it.state.isFinished })
  }
  @Test fun semItemAbreSomenteOApp() {
    val json = JSONObject(body(1))
    json.getJSONArray("avisos").getJSONObject(0).put("item", "")
    poll(body = json.toString())
    assertNull(shadowOf(manager.activeNotifications.single().notification.contentIntent).savedIntent.data)
  }
  @Test fun desligarTentaServidorComTokenAntigoMesmoComFalhaDeRede() {
    var called = false
    AvisosStore(context).unregister(AvisosHttp { url, token, body ->
      called = true
      assertNull(AvisosStore(context).owner())
      assertEquals(session.url + "app", url)
      assertEquals(session.token, token)
      assertFalse(JSONObject(body!!).getBoolean("ligado"))
      assertEquals(session.aparelho, JSONObject(body).getString("aparelho"))
      throw java.io.IOException()
    }, { session })
    assertTrue(called)
    assertNull(AvisosStore(context).owner())
  }
  @Test fun revogarDuranteConsultaNaoAvanca() {
    AvisosWorker.poll(context, AvisosHttp { _, _, _ ->
      shadowOf(context).denyPermissions(Manifest.permission.POST_NOTIFICATIONS)
      AvisosResponse(200, body(2))
    }, { session })
    assertEquals(0, manager.activeNotifications.size)
    assertEquals(10L, prefs.getLong("cursor", 0))
  }

  @Test fun respostaInvalidaNaoPostaParteDaRodada() {
    val json = JSONObject(body(2))
    json.getJSONArray("avisos").getJSONObject(1).remove("titulo")
    poll(body = json.toString())
    assertEquals(0, manager.activeNotifications.size)
    assertEquals(10L, prefs.getLong("cursor", 0))
  }

  @Test fun naoAvancaCursorAlemDoUltimoInformado() {
    val json = JSONObject(body(2)).put("ultimo", 11)
    poll(body = json.toString())
    assertEquals(0, manager.activeNotifications.size)
    assertEquals(10L, prefs.getLong("cursor", 0))
  }

  @Test fun mesmaTagFicaComOAvisoMaisNovoMesmoComRespostaForaDeOrdem() {
    val json = JSONObject(body(2, "serie"))
    val original = json.getJSONArray("avisos")
    json.put("avisos", JSONArray().put(original.getJSONObject(1)).put(original.getJSONObject(0)))
    poll(body = json.toString())
    assertEquals(1, manager.activeNotifications.size)
    assertEquals("Título 12", manager.activeNotifications.single().notification.extras.getString("android.title"))
  }

  @Test fun resumoNaoColideComTagFornecidaPeloServidor() {
    val json = JSONObject(body(7))
    json.getJSONArray("avisos").getJSONObject(0).put("tag", "resumo")
    poll(body = json.toString())
    assertEquals(6, manager.activeNotifications.size)
  }

  @Test fun hashesIguaisNaoMisturamNotificacoesNemPendingIntents() {
    assertEquals("FB".hashCode(), "Ea".hashCode())
    val json = JSONObject(body(2))
    json.getJSONArray("avisos").getJSONObject(0).put("tag", "FB")
    json.getJSONArray("avisos").getJSONObject(1).put("tag", "Ea")
    poll(body = json.toString())
    assertEquals(2, manager.activeNotifications.size)
    val items = manager.activeNotifications.map {
      shadowOf(it.notification.contentIntent).savedIntent.data?.getQueryParameter("item")
    }.toSet()
    assertEquals(setOf("item_11", "item_12"), items)
  }

  @Test fun desligarDuranteConsultaDescartaRespostaECancelaNotificacoesAnteriores() {
    poll()
    assertEquals(1, manager.activeNotifications.size)
    val current = session.copy(cursor = 11)
    AvisosWorker.poll(context, AvisosHttp { _, _, _ ->
      AvisosStore(context).disable()
      AvisosResponse(200, body(2))
    }, { current })
    assertNull(AvisosStore(context).owner())
    assertEquals(0, manager.activeNotifications.size)
  }

  @Test fun respostaAtrasadaNaoRecuaCursorNemRepeteAviso() {
    AvisosWorker.poll(context, AvisosHttp { _, _, _ ->
      prefs.edit().putLong("cursor", 20).commit()
      AvisosResponse(200, body(2))
    }, { session })
    assertEquals(0, manager.activeNotifications.size)
    assertEquals(20L, prefs.getLong("cursor", 0))
  }

  @Test fun erroDoServidorMantemInscricaoECursor() {
    poll(status = 500)
    assertEquals(session.owner, AvisosStore(context).owner())
    assertEquals(0, manager.activeNotifications.size)
    assertEquals(10L, prefs.getLong("cursor", 0))
  }

  @Test fun estadoDesligadoNaoConsultaServidor() {
    AvisosStore(context).disable()
    AvisosWorker.poll(context, AvisosHttp { _, _, _ -> fail("Não deve consultar"); error("HTTP inesperado") })
    assertEquals(0, manager.activeNotifications.size)
  }

  @Test fun semTokenLegivelAindaDesligaLocalmente() {
    var called = false
    AvisosStore(context).unregister(AvisosHttp { _, _, _ -> called = true; AvisosResponse(200, "") },
      { throw java.security.GeneralSecurityException() })
    assertFalse(called)
    assertNull(AvisosStore(context).owner())
    assertEquals(session.aparelho, AvisosStore(context).aparelho())
  }

}
