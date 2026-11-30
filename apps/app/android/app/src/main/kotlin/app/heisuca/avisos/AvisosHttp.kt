package app.heisuca.avisos

import java.net.HttpURLConnection
import java.net.URI

internal data class AvisosResponse(val status: Int, val body: String)
internal fun interface AvisosHttp {
  fun request(url: String, token: String, body: String?): AvisosResponse
}

/** Não segue redirecionamentos: o token fica exclusivamente no destino configurado. */
internal object AvisosNetwork : AvisosHttp {
  override fun request(url: String, token: String, body: String?): AvisosResponse {
    val uri = URI(url)
    require(uri.scheme == "https" && !uri.host.isNullOrEmpty() && uri.userInfo == null)
    val connection = uri.toURL().openConnection() as HttpURLConnection
    try {
      connection.instanceFollowRedirects = false
      connection.connectTimeout = 15_000
      connection.readTimeout = 15_000
      connection.setRequestProperty("X-Emby-Token", token)
      if (body != null) {
        connection.requestMethod = "POST"
        connection.doOutput = true
        connection.setRequestProperty("Content-Type", "application/json")
        connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
      }
      val status = connection.responseCode
      return AvisosResponse(status, if (status == 200) connection.inputStream.bufferedReader().use { it.readText() } else "")
    } finally { connection.disconnect() }
  }
}
