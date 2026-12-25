package app.heisuca

import android.app.Activity
import android.app.Application
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Bundle
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ConcurrentHashMap

/**
 * O ícone acompanha Shikkoku, Hisui ou Sumi; só um alias fica ativo.
 * IconeIsis e IconeHeitor conservam os identificadores históricos das instalações.
 * Desligar o alias pelo qual a tela foi aberta faz o Android destruir essa tela: quem voltasse ao app veria a abertura
 * inteira de novo. Por isso, no celular, o ícone só troca quando não há tela viva: na hora em que o app é fechado ou,
 * se o Android encerrou o processo, por um trabalho marcado (CgflixAppIconWorker). Na TV, troca ao sair da tela.
 */
internal object CgflixAppIconChannel {
  private const val TAG = "CgflixAppIcon"
  private const val CHANNEL = "br.com.docaio.cgflix/app_icon"
  internal const val ISIS = "app.heisuca.IconeIsis"
  internal const val HEITOR = "app.heisuca.IconeHeitor"
  internal const val SUMI = "app.heisuca.IconeSumi"
  internal val ICONES = listOf(ISIS, HEITOR, SUMI)

  @Volatile internal var wanted: String? = null
  private var watched: Application? = null
  private val liveScreens = ConcurrentHashMap.newKeySet<Activity>()

  internal fun hasLiveScreen() = liveScreens.isNotEmpty()

  /** Chamado dentro do onCreate de [activity], quando o aviso de "criada" desta tela já passou. */
  internal fun watch(activity: Activity) {
    val app = activity.application
    if (watched !== app) {
      watched = app
      liveScreens.clear()
      app.registerActivityLifecycleCallbacks(BackgroundWatcher(app))
    }
    liveScreens.add(activity)
  }

  fun register(messenger: BinaryMessenger, activity: Activity) {
    watch(activity)
    MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
      if (call.method != "setTheme") {
        result.notImplemented()
        return@setMethodCallHandler
      }
      wanted = when (call.argument<String>("tema")) {
        "sumi" -> SUMI
        "hisui" -> HEITOR
        else -> if (call.argument<Boolean>("heitor") == true) HEITOR else ISIS
      }
      result.success(null)
    }
  }

  private fun isApplied(context: Context, target: String) = ICONES.all {
    isEnabled(context.packageManager, ComponentName(context.packageName, it), default = it == ISIS) == (it == target)
  }

  /** Falso quando o Android recusou a troca: quem chamou decide se tenta de novo. */
  internal fun apply(context: Context, target: String): Boolean {
    if (isApplied(context, target)) return true
    val pm = context.packageManager
    val on = ComponentName(context.packageName, target)
    val others = ICONES.filter { it != target }.map { ComponentName(context.packageName, it) }
    try {
      // Primeiro liga o novo: o launcher nunca fica sem ícone.
      pm.setComponentEnabledSetting(on, PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
      others.forEach { pm.setComponentEnabledSetting(it, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP) }
      return true
    } catch (e: Exception) {
      Log.w(TAG, "não deu para trocar o ícone do app", e)
      return false
    }
  }

  private fun isEnabled(pm: PackageManager, component: ComponentName, default: Boolean) = when (pm.getComponentEnabledSetting(component)) {
    PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
    PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> default
    else -> false
  }

  /** Vê quando o app sai da tela e quando a última tela é fechada. */
  private class BackgroundWatcher(private val app: Application) : Application.ActivityLifecycleCallbacks {
    private var started = 0

    override fun onActivityStarted(activity: Activity) {
      started++
    }

    override fun onActivityStopped(activity: Activity) {
      started--
      // Girar a tela recria a atividade: não é sair do app
      if (started <= 0 && !activity.isChangingConfigurations) {
        started = 0
        val target = wanted ?: return
        when {
          TvDetection.isTv(app) -> apply(app, target)
          isApplied(app, target) -> pending { CgflixAppIconWorker.desmarcar(app) }
          else -> pending { CgflixAppIconWorker.marcar(app, target) }
        }
      }
    }

    override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) {
      liveScreens.add(activity)
    }

    override fun onActivityResumed(activity: Activity) {}

    override fun onActivityPaused(activity: Activity) {}

    override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) {}

    override fun onActivityDestroyed(activity: Activity) {
      liveScreens.remove(activity)
      // Só quando a pessoa fechou de verdade; tela que o Android recolheu fica para o trabalho marcado
      if (hasLiveScreen() || !activity.isFinishing || activity.isChangingConfigurations || TvDetection.isTv(app)) return
      // Recusada, a troca marcada ao sair da tela continua valendo
      if (apply(app, wanted ?: return)) pending { CgflixAppIconWorker.desmarcar(app) }
    }

    /** O ícone é detalhe: se o agendador do Android falhar, o app segue e a próxima saída tenta de novo. */
    private fun pending(change: () -> Unit) {
      runCatching(change).onFailure { Log.w(TAG, "não deu para marcar a troca do ícone", it) }
    }
  }
}
