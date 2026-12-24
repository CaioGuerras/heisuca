package app.heisuca

import android.app.Activity
import android.content.ComponentName
import android.content.pm.PackageManager
import androidx.work.Configuration
import androidx.work.ListenableWorker
import androidx.work.WorkInfo
import androidx.work.WorkManager
import androidx.work.testing.TestListenableWorkerBuilder
import androidx.work.testing.WorkManagerTestInitHelper
import androidx.work.workDataOf
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.android.controller.ActivityController
import org.robolectric.annotation.Config

/** Trocar o ícone desliga o alias pelo qual a tela foi aberta, e o Android destrói essa tela. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [33])
class CgflixAppIconTest {
  private val app get() = RuntimeEnvironment.getApplication()
  private val pm get() = app.packageManager

  @Before fun setup() {
    CgflixAppIconChannel.wanted = null
    WorkManagerTestInitHelper.initializeTestWorkManager(app, Configuration.Builder().setExecutor { it.run() }.build())
    shadowOf(pm).setSystemFeature(PackageManager.FEATURE_TOUCHSCREEN, true)
  }

  private fun ligados() = CgflixAppIconChannel.ICONES.filter {
    when (pm.getComponentEnabledSetting(ComponentName(app.packageName, it))) {
      PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
      PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> it == CgflixAppIconChannel.ISIS
      else -> false
    }
  }

  private fun telaAberta(): ActivityController<Activity> {
    val tela = Robolectric.buildActivity(Activity::class.java).create()
    CgflixAppIconChannel.watch(tela.get())
    return tela.start().resume()
  }

  private fun trocasMarcadas() = WorkManager.getInstance(app).getWorkInfosForUniqueWork(CgflixAppIconWorker.NOME).get()
    .filter { it.state == WorkInfo.State.ENQUEUED }

  private fun rodarTroca(alvo: String) = TestListenableWorkerBuilder<CgflixAppIconWorker>(app)
    .setInputData(workDataOf(CgflixAppIconWorker.ALVO to alvo)).build().startWork().get()

  @Test fun sairDoAppGuardaATelaEDeixaATrocaMarcada() {
    val tela = telaAberta()
    CgflixAppIconChannel.wanted = CgflixAppIconChannel.HEITOR
    tela.pause().stop()
    assertEquals(listOf(CgflixAppIconChannel.ISIS), ligados())
    assertEquals(1, trocasMarcadas().size)
    assertEquals(ListenableWorker.Result.retry(), rodarTroca(CgflixAppIconChannel.HEITOR))
    assertEquals(listOf(CgflixAppIconChannel.ISIS), ligados())
  }

  @Test fun semTelaVivaATrocaMarcadaAcontece() {
    telaAberta().pause().stop().destroy()
    assertEquals(ListenableWorker.Result.success(), rodarTroca(CgflixAppIconChannel.HEITOR))
    assertEquals(listOf(CgflixAppIconChannel.HEITOR), ligados())
  }

  @Test fun fecharOAppTrocaNaHoraENaoDeixaNadaMarcado() {
    val tela = telaAberta()
    CgflixAppIconChannel.wanted = CgflixAppIconChannel.SUMI
    tela.get().finish()
    tela.pause().stop().destroy()
    assertEquals(listOf(CgflixAppIconChannel.SUMI), ligados())
    assertEquals(0, trocasMarcadas().size)
  }

  @Test fun voltarAoTemaDeAntesDesmarcaATroca() {
    val tela = telaAberta()
    CgflixAppIconChannel.wanted = CgflixAppIconChannel.HEITOR
    tela.pause().stop()
    tela.restart().resume() // restart() já passa pelo start()
    CgflixAppIconChannel.wanted = CgflixAppIconChannel.ISIS
    tela.pause().stop()
    assertEquals(0, trocasMarcadas().size)
    assertEquals(listOf(CgflixAppIconChannel.ISIS), ligados())
  }

  @Test fun naTvContinuaTrocandoAoSair() {
    shadowOf(pm).setSystemFeature(PackageManager.FEATURE_LEANBACK, true)
    val tela = telaAberta()
    CgflixAppIconChannel.wanted = CgflixAppIconChannel.SUMI
    tela.pause().stop()
    assertEquals(listOf(CgflixAppIconChannel.SUMI), ligados())
    assertEquals(0, trocasMarcadas().size)
  }
}
