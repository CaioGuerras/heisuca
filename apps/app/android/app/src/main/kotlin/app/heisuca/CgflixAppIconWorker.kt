package app.heisuca

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.work.BackoffPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit

/** Troca o ícone depois que o app fechou. O alvo vai nos dados porque o processo pode ter morrido até lá. */
class CgflixAppIconWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
  override fun doWork(): Result {
    val alvo = inputData.getString(ALVO)
    if (alvo !in CgflixAppIconChannel.ICONES) return Result.failure()
    return naThreadDasTelas {
      val trocou = !CgflixAppIconChannel.hasLiveScreen() && CgflixAppIconChannel.apply(applicationContext, alvo!!)
      if (trocou) Result.success() else Result.retry()
    }
  }

  /** As telas nascem nesta thread: nenhuma abre entre a conferência e a troca. */
  private fun <T> naThreadDasTelas(fazer: () -> T): T {
    val tarefa = FutureTask(fazer)
    val telas = Looper.getMainLooper()
    if (Looper.myLooper() == telas) tarefa.run() else Handler(telas).post(tarefa)
    return tarefa.get()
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
