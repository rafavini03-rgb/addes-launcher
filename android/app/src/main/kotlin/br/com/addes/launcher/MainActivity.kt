package br.com.addes.launcher

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private val acao = "br.com.addes.launcher.INSTALACAO"
    private val principal = Handler(Looper.getMainLooper())
    private var espera: MethodChannel.Result? = null
    private var sessaoAtual = -1

    private val ouvinte = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -2) != sessaoAtual) return
            val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
            when (status) {
                PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                    val confirmar = if (Build.VERSION.SDK_INT >= 33) {
                        intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                    } else {
                        @Suppress("DEPRECATION")
                        intent.getParcelableExtra(Intent.EXTRA_INTENT)
                    }
                    if (confirmar == null) terminar("falhou", "O Android não abriu a confirmação.")
                    else startActivity(confirmar.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                }
                PackageInstaller.STATUS_SUCCESS -> terminar(null, null)
                PackageInstaller.STATUS_FAILURE_ABORTED -> terminar("cancelado", intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE))
                PackageInstaller.STATUS_FAILURE_CONFLICT, PackageInstaller.STATUS_FAILURE_INCOMPATIBLE ->
                    terminar("conflito", intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE))
                PackageInstaller.STATUS_FAILURE_STORAGE -> terminar("espaco", null)
                PackageInstaller.STATUS_FAILURE_BLOCKED -> terminar("bloqueado", intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE))
                else -> terminar("falhou", intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE))
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(ouvinte, IntentFilter(acao), Context.RECEIVER_NOT_EXPORTED)
        else @Suppress("UnspecifiedRegisterReceiverFlag") registerReceiver(ouvinte, IntentFilter(acao))

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "addes_launcher/nativo").setMethodCallHandler { call, result ->
            val pacote = call.argument<String>("pacote") ?: ""
            when (call.method) {
                "pasta" -> result.success(filesDir.path)
                "instalado" -> result.success(instalado(pacote))
                "pacoteDoArquivo" -> result.success(
                    packageManager.getPackageArchiveInfo(call.argument<String>("arquivo")!!, 0)?.packageName
                )
                "podeInstalar" -> result.success(packageManager.canRequestPackageInstalls())
                "pedirPermissao" -> {
                    startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                    result.success(null)
                }
                "instalar" -> instalar(call.argument<String>("arquivo")!!, pacote, result)
                "abrir" -> {
                    val i = packageManager.getLaunchIntentForPackage(pacote)
                        ?: packageManager.getLeanbackLaunchIntentForPackage(pacote)
                    if (i != null) startActivity(i)
                    result.success(i != null)
                }
                "desinstalar" -> {
                    startActivity(Intent(Intent.ACTION_DELETE, Uri.parse("package:$pacote")))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        unregisterReceiver(ouvinte)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun instalado(pacote: String): Map<String, Any?>? = try {
        val p = packageManager.getPackageInfo(pacote, 0)
        val codigo = if (Build.VERSION.SDK_INT >= 28) p.longVersionCode else @Suppress("DEPRECATION") p.versionCode.toLong()
        mapOf("versao" to p.versionName, "codigo" to codigo)
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }

    private fun instalar(arquivo: String, pacote: String, result: MethodChannel.Result) {
        if (espera != null) {
            result.error("ocupado", "Já existe uma instalação em andamento.", null)
            return
        }
        espera = result
        val instalador = packageManager.packageInstaller
        // Copiar o APK pode levar alguns segundos; fora da tela principal.
        thread {
            var id = -1
            try {
                val p = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
                p.setAppPackageName(pacote)
                if (Build.VERSION.SDK_INT >= 31) {
                    p.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
                }
                id = instalador.createSession(p)
                sessaoAtual = id
                instalador.openSession(id).use { s ->
                    val f = File(arquivo)
                    s.openWrite("app.apk", 0, f.length()).use { saida ->
                        f.inputStream().use { it.copyTo(saida, 1 shl 16) }
                        s.fsync(saida)
                    }
                    val i = Intent(acao).setPackage(packageName)
                    // O sistema precisa preencher o resultado, por isso MUTABLE.
                    val marca = PendingIntent.FLAG_UPDATE_CURRENT or
                        (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
                    s.commit(PendingIntent.getBroadcast(this, id, i, marca).intentSender)
                }
            } catch (e: Exception) {
                if (id != -1) try { instalador.abandonSession(id) } catch (_: Exception) {}
                principal.post { terminar("falhou", e.message) }
            }
        }
    }

    private fun terminar(erro: String?, texto: String?) {
        val r = espera ?: return
        espera = null
        if (erro == null) r.success(null) else r.error(erro, texto, null)
    }
}
