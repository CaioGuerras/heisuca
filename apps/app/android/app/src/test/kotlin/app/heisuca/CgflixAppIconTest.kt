package app.heisuca

import android.app.Activity
import android.content.ComponentName
import android.content.pm.PackageManager
import android.os.Looper
import androidx.work.Configuration
import androidx.work.ListenableWorker
import androidx.work.WorkInfo
import androidx.work.WorkManager
import androidx.work.testing.TestListenableWorkerBuilder
import androidx.work.testing.TestWorkerBuilder
import androidx.work.testing.WorkManagerTestInitHelper
import androidx.work.workDataOf
import java.util.concurrent.Executors
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.After
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.android.controller.ActivityController
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.shadows.ShadowApplicationPackageManager

/** O Android das trocas de ícone: anota em que thread cada uma foi pedida e recusa quando [recusar] está ligado. */
@Implements(className = "android.app.ApplicationPackageManager", isInAndroidSdk = false)
class TrocasDeIcone : ShadowApplicationPackageManager() {
  @Implementation
  public override fun setComponentEnabledSetting(componentName: ComponentName, newState: Int, flags: Int) {
    naThreadDasTelas += Looper.myLooper() == Looper.getMainLooper()
    if (recusar) throw IllegalStateException("troca recusada")
    super.setComponentEnabledSetting(componentName, newState, flags)
  }

  companion object {
    @Volatile var recusar = false
    val naThreadDasTelas: MutableList<Boolean> = java.util.Collections.synchronizedList(mutableListOf())
  }
}

/** Trocar o ícone desliga o alias pelo qual a tela foi aberta, e o Android destrói essa tela. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [33], shadows = [TrocasDeIcone::class])
class CgflixAppIconTest {
  private val app get() = RuntimeEnvironment.getApplication()
  private val pm get() = app.packageManager

  @Before fun setup() {
    CgflixAppIconChannel.wanted = null
    TrocasDeIcone.naThreadDasTelas.clear()
    WorkManagerTestInitHelper.initializeTestWorkManager(app, Configuration.Builder().setExecutor { it.run() }.build())
    shadowOf(pm).setSystemFeature(PackageManager.FEATURE_TOUCHSCREEN, true)
  }

  // O Robolectric também liga componentes ao subir o app do teste seguinte, antes do setup
  @After fun aceitarDeNovo() {
    TrocasDeIcone.recusar = false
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

  /** Fora da thread das telas, o app poderia reabrir entre a conferência e a troca, e a troca derrubaria a tela nova. */
  @Test fun aTrocaMarcadaConfereETrocaNaThreadDasTelas() {
    telaAberta().pause().stop().destroy()
    val segundoPlano = Executors.newSingleThreadExecutor()
    try {
      val troca = TestWorkerBuilder.from(app, CgflixAppIconWorker::class.java, segundoPlano)
        .setInputData(workDataOf(CgflixAppIconWorker.ALVO to CgflixAppIconChannel.HEITOR)).build().startWork()
      val prazo = System.nanoTime() + 5_000_000_000
      while (!troca.isDone && System.nanoTime() < prazo) {
        shadowOf(Looper.getMainLooper()).idle()
        Thread.sleep(5)
      }
      assertTrue(troca.isDone)
      assertEquals(ListenableWorker.Result.success(), troca.get())
      assertEquals(listOf(CgflixAppIconChannel.HEITOR), ligados())
      assertEquals(setOf(true), TrocasDeIcone.naThreadDasTelas.toSet())
    } finally {
      segundoPlano.shutdownNow()
    }
  }

  @Test fun trocaRecusadaPeloAndroidTentaDeNovo() {
    telaAberta().pause().stop().destroy()
    TrocasDeIcone.recusar = true
    assertEquals(ListenableWorker.Result.retry(), rodarTroca(CgflixAppIconChannel.HEITOR))
    TrocasDeIcone.recusar = false
    assertEquals(ListenableWorker.Result.success(), rodarTroca(CgflixAppIconChannel.HEITOR))
    assertEquals(listOf(CgflixAppIconChannel.HEITOR), ligados())
  }

  @Test fun fecharOAppComATrocaRecusadaDeixaATrocaMarcada() {
    val tela = telaAberta()
    CgflixAppIconChannel.wanted = CgflixAppIconChannel.SUMI
    TrocasDeIcone.recusar = true
    tela.get().finish()
    tela.pause().stop().destroy()
    assertEquals(listOf(CgflixAppIconChannel.ISIS), ligados())
    assertEquals(1, trocasMarcadas().size)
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
