package app.heisuca.avisos

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.net.URI
import java.util.concurrent.Executors

class AvisosPlugin : FlutterPlugin, ActivityAware, PluginRegistry.RequestPermissionsResultListener {
  private lateinit var channel: MethodChannel
  private lateinit var store: AvisosStore
  private var activity: Activity? = null
  private var binding: ActivityPluginBinding? = null
  private var permissionResult: MethodChannel.Result? = null
  private val io = Executors.newSingleThreadExecutor()
  private val main = Handler(Looper.getMainLooper())
  override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
    store = AvisosStore(binding.applicationContext)
    channel = MethodChannel(binding.binaryMessenger, "app.heisuca/avisos")
    channel.setMethodCallHandler { call, result ->
      if (call.method == "pedirPermissao") {
        val currentActivity = activity
        if (Build.VERSION.SDK_INT < 33 || AvisosWorker.permitted(store.context)) {
          result.success(AvisosWorker.permitted(store.context))
        } else if (currentActivity == null || permissionResult != null) {
          result.success(false)
        } else {
          permissionResult = result
          ActivityCompat.requestPermissions(currentActivity, arrayOf(Manifest.permission.POST_NOTIFICATIONS), 7351)
        }
        return@setMethodCallHandler
      }
      io.execute {
        try {
          val value: Any? = when (call.method) {
            "estado" -> {
              val owner = store.owner()
              mapOf("ligado" to (owner != null), "owner" to owner, "aparelho" to store.aparelho())
            }
            "ligar" -> {
              val url = call.argument<String>("url")!!
              val uri = URI(url)
              require(uri.scheme == "https" && !uri.host.isNullOrBlank() && uri.userInfo == null &&
                uri.query == null && uri.fragment == null && url.endsWith("/"))
              val token = call.argument<String>("token")!!.also { require(it.isNotBlank()) }
              val owner = call.argument<String>("owner")!!.also { require(it.isNotBlank()) }
              require(call.argument<String>("aparelho") == store.aparelho())
              val cursor = call.argument<Number>("cursor")!!.toLong().also { require(it >= 0) }
              check(AvisosWorker.permitted(store.context))
              AvisosWorker.createChannel(store.context)
              try { store.enable(url, token, owner, cursor) } catch (e: Exception) { store.disable(); throw e }
              true
            }
            "desligar" -> {
              store.unregister() // Cancela localmente antes da tentativa com o token antigo.
              true
            }
            else -> null
          }
          main.post {
            if (call.method in setOf("estado", "ligar", "desligar")) result.success(value) else result.notImplemented()
          }
        } catch (_: Exception) { main.post { result.error("avisos", "Não foi possível salvar os avisos.", null) } }
      }
    }
  }
  override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
    channel.setMethodCallHandler(null)
    permissionResult?.success(false)
    permissionResult = null
    io.shutdown()
  }
  override fun onAttachedToActivity(binding: ActivityPluginBinding) {
    this.binding = binding
    activity = binding.activity
    binding.addRequestPermissionsResultListener(this)
  }
  override fun onDetachedFromActivity() {
    binding?.removeRequestPermissionsResultListener(this)
    binding = null
    activity = null
    permissionResult?.success(false)
    permissionResult = null
  }
  override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)
  override fun onDetachedFromActivityForConfigChanges() {
    binding?.removeRequestPermissionsResultListener(this)
    binding = null
    activity = null
  }
  override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray): Boolean {
    if (requestCode != 7351) return false
    permissionResult?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED && AvisosWorker.permitted(store.context))
    permissionResult = null
    return true
  }
}
