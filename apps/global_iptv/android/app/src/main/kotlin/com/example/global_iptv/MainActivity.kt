package com.example.global_iptv

import android.app.PictureInPictureParams
import android.content.Context
import android.content.Intent
import android.net.wifi.WifiManager
import android.provider.Settings
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.os.Environment
import android.os.storage.StorageManager
import android.util.Rational
import android.content.ActivityNotFoundException
import android.net.Uri
import androidx.core.content.FileProvider
import java.io.File
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import android.Manifest
import io.flutter.plugin.common.MethodChannel

/**
 * Imagem sobre imagem (PiP): o Flutter liga a entrada automática só
 * enquanto um vídeo está a tocar (canal "global_iptv/pip").
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val ENGINE = "principal"
    }

    private var channel: MethodChannel? = null
    private var autoEnter = false
    private var ratio = Rational(16, 9)

    /**
     * O motor Flutter fica guardado: se a app for fechada a meio de uma
     * gravação ou transferência, o Dart continua a correr (com o
     * KeepAliveService) e, ao abrir de novo, reaproveita o mesmo motor.
     */
    override fun provideFlutterEngine(context: Context): FlutterEngine {
        val cache = FlutterEngineCache.getInstance()
        cache.get(ENGINE)?.let { return it }
        val engine = FlutterEngine(context.applicationContext)
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        cache.put(ENGINE, engine)
        return engine
    }

    override fun shouldDestroyEngineWithHost(): Boolean =
        !KeepAliveService.running && !isChangingConfigurations

    override fun onDestroy() {
        val keep = !shouldDestroyEngineWithHost()
        if (keep) {
            // Sem ecrã: o Dart fecha o leitor (o som não continua) e a
            // gravação segue.
            background?.invokeMethod("hostClosed", null)
        } else if (!isChangingConfigurations) {
            FlutterEngineCache.getInstance().remove(ENGINE)
        }
        super.onDestroy()
    }

    private var background: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Gravar/descarregar com a app fechada.
        background = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "global_iptv/background").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        askNotifications()
                        KeepAliveService.update(
                            applicationContext,
                            call.argument<String>("title") ?: "GLOBAL IPTV",
                            call.argument<String>("text") ?: "",
                        )
                        result.success(null)
                    }
                    "stop" -> {
                        KeepAliveService.stop(applicationContext)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // Leitor de áudio: ecrã de bloqueio, notificação e auscultadores.
        MediaControls.channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "global_iptv/media").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "update" -> {
                        try {
                            askNotifications()
                        } catch (_: Exception) {
                        }
                        (call.arguments as? Map<*, *>)?.let { MediaControls.update(applicationContext, it) }
                        result.success(null)
                    }
                    "release" -> {
                        MediaControls.release(applicationContext)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        val pip = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "global_iptv/pip")
        pip.setMethodCallHandler { call, result ->
            when (call.method) {
                "isSupported" -> result.success(supported())
                "setAutoEnter" -> {
                    autoEnter = call.argument<Boolean>("enabled") == true
                    ratio = clampRatio(
                        call.argument<Int>("width") ?: 16,
                        call.argument<Int>("height") ?: 9,
                    )
                    updateParams()
                    result.success(null)
                }
                "enter" -> result.success(enter())
                else -> result.notImplemented()
            }
        }
        channel = pip
        // Enviar para a TV: autorização de multicast (procurar Chromecasts)
        // e atalho para "Transmitir ecrã" do sistema.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "global_iptv/cast")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "lock" -> { lockMulticast(true); result.success(null) }
                    "unlock" -> { lockMulticast(false); result.success(null) }
                    "castSettings" -> result.success(openCastSettings())
                    else -> result.notImplemented()
                }
            }
        // Conteúdo local: ler discos, pens e cartões SD.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "global_iptv/storage")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasAccess" -> result.success(hasStorageAccess())
                    "requestAccess" -> { requestStorageAccess(); result.success(null) }
                    "volumes" -> result.success(storageVolumes())
                    else -> result.notImplemented()
                }
            }
        // Atualização automática: instala o APK descarregado pela app.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "global_iptv/update")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "install" -> result.success(installApk(call.argument<String>("path") ?: ""))
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * "permission": abriu as definições para autorizar a app a instalar
     * (o utilizador volta e carrega de novo); "started": abriu o instalador.
     */
    private fun installApk(path: String): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            try {
                startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:$packageName"),
                    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
            } catch (_: ActivityNotFoundException) {
                try {
                    startActivity(Intent(Settings.ACTION_SECURITY_SETTINGS))
                } catch (_: ActivityNotFoundException) {
                }
            }
            return "permission"
        }
        val file = File(path)
        if (!file.exists()) return "missing"
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            startActivity(intent)
            "started"
        } catch (_: ActivityNotFoundException) {
            "failed"
        }
    }

    private fun hasStorageAccess(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
        }

    /**
     * Android 11+: abre "Acesso a todos os ficheiros" desta app (algumas
     * boxes só têm a lista geral). Android 10 ou anterior: pede a
     * permissão de armazenamento.
     */
    private fun requestStorageAccess() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val intents = listOf(
                Intent(
                    Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                    Uri.parse("package:$packageName"),
                ),
                Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION),
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:$packageName"),
                ),
            )
            for (intent in intents) {
                try {
                    startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    return
                } catch (_: Exception) {
                }
            }
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            requestPermissions(arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE), 42)
        }
    }

    /** Memória interna, cartões SD e discos/pens USB montados. */
    private fun storageVolumes(): List<Map<String, Any>> {
        val found = mutableListOf<Map<String, Any>>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            try {
                val manager = getSystemService(Context.STORAGE_SERVICE) as StorageManager
                for (volume in manager.storageVolumes) {
                    if (volume.state != Environment.MEDIA_MOUNTED &&
                        volume.state != Environment.MEDIA_MOUNTED_READ_ONLY
                    ) continue
                    val path = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        volume.directory?.absolutePath
                    } else {
                        try {
                            volume.javaClass.getMethod("getPath").invoke(volume) as? String
                        } catch (_: Exception) {
                            null
                        }
                    } ?: continue
                    found.add(
                        mapOf(
                            "path" to path,
                            "label" to (volume.getDescription(this) ?: path),
                            "removable" to volume.isRemovable,
                        ),
                    )
                }
            } catch (_: Exception) {
            }
        }
        return found
    }

    private var askedNotifications = false

    /** Android 13+: a notificação da gravação precisa de autorização. */
    private fun askNotifications() {
        if (askedNotifications || Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        askedNotifications = true
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 41)
        }
    }

    private var multicast: WifiManager.MulticastLock? = null

    private fun lockMulticast(on: Boolean) {
        try {
            if (on) {
                if (multicast == null) {
                    val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                    multicast = wifi.createMulticastLock("global_iptv_cast").apply {
                        setReferenceCounted(false)
                    }
                }
                multicast?.acquire()
            } else {
                multicast?.release()
            }
        } catch (e: Exception) {
        }
    }

    private fun openCastSettings(): Boolean {
        for (action in listOf(Settings.ACTION_CAST_SETTINGS, "android.settings.WIFI_DISPLAY_SETTINGS")) {
            try {
                startActivity(Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (e: Exception) {
            }
        }
        return false
    }

    private fun supported(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    /** O Android só aceita proporções entre 1:2,39 e 2,39:1. */
    private fun clampRatio(width: Int, height: Int): Rational {
        if (width <= 0 || height <= 0) return Rational(16, 9)
        val r = width.toDouble() / height
        return when {
            r > 2.39 -> Rational(239, 100)
            r < 1 / 2.39 -> Rational(100, 239)
            else -> Rational(width, height)
        }
    }

    private fun params(): PictureInPictureParams? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null
        val builder = PictureInPictureParams.Builder().setAspectRatio(ratio)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setAutoEnterEnabled(autoEnter)
        }
        return builder.build()
    }

    private fun updateParams() {
        if (!supported()) return
        val p = params() ?: return
        try {
            setPictureInPictureParams(p)
        } catch (e: IllegalStateException) {
        } catch (e: IllegalArgumentException) {
        }
    }

    private fun enter(): Boolean {
        if (!supported()) return false
        val p = params() ?: return false
        return try {
            enterPictureInPictureMode(p)
        } catch (e: IllegalStateException) {
            false
        } catch (e: IllegalArgumentException) {
            false
        }
    }

    /** Android 8 a 11: entra ao carregar em Início durante a reprodução. */
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (autoEnter && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) enter()
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        channel?.invokeMethod("changed", isInPictureInPictureMode)
    }
}
