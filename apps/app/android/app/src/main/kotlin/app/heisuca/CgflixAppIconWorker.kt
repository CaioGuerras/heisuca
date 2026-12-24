package app.heisuca

import android.content.Context
import androidx.work.BackoffPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import java.util.concurrent.TimeUnit

/** Troca o ícone depois que o app fechou. O alvo vai nos dados porque o processo pode ter morrido até lá. */
class CgflixAppIconWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
  override fun doWork(): Result {
    val alvo = inputData.getString(ALVO)
    if (alvo !in CgflixAppIconChannel.ICONES) return Result.failure()
    if (CgflixAppIconChannel.hasLiveScreen()) return Result.retry()
    CgflixAppIconChannel.apply(applicationContext, alvo!!)
    return Result.success()
  }

  companion object {
    const val NOME = "heisuca_icone"
    const val ALVO = "alvo"
    private const val ESPERA_MIN = 30L

    fun marcar(context: Context, alvo: String) {
      val pedido = OneTimeWorkRequestBuilder<CgflixAppIconWorker>()
        .setInputData(workDataOf(ALVO to alvo))
        .setInitialDelay(ESPERA_MIN, TimeUnit.MINUTES)
        .setBackoffCriteria(BackoffPolicy.LINEAR, ESPERA_MIN, TimeUnit.MINUTES)
        .build()
      WorkManager.getInstance(context).enqueueUniqueWork(NOME, ExistingWorkPolicy.REPLACE, pedido)
    }

    fun desmarcar(context: Context) {
      WorkManager.getInstance(context).cancelUniqueWork(NOME)
    }
  }
}
