package com.example.global_iptv

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat

/**
 * Mantém a app viva enquanto grava ou descarrega, mesmo depois de a fechar
 * (serviço em primeiro plano com notificação). A parte em Dart continua a
 * correr porque o motor Flutter não é destruído (ver MainActivity).
 */
class KeepAliveService : Service() {
    companion object {
        @Volatile
        var running = false
            private set

        private const val CHANNEL = "gravacoes"
        private const val ID = 4207

        private const val MEDIA_CHANNEL = "musica"

        /** Última notificação de gravação/transferência (volta depois da música). */
        private var downloadTitle: String? = null
        private var downloadText: String? = null

        /** O serviço a correr (para atualizar a notificação sem o reiniciar). */
        private var instance: KeepAliveService? = null

        private fun start(context: Context, intent: Intent) {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Exception) {
                // Android 12+ pode recusar começar com a app em segundo plano.
            }
        }

        fun update(context: Context, title: String, text: String) {
            downloadTitle = title
            downloadText = text
            // Enquanto há música, a notificação é a do leitor.
            if (MediaControls.active) return
            start(
                context,
                Intent(context, KeepAliveService::class.java)
                    .putExtra("title", title)
                    .putExtra("text", text),
            )
        }

        fun stop(context: Context) {
            downloadTitle = null
            downloadText = null
            if (MediaControls.active) return
            context.stopService(Intent(context, KeepAliveService::class.java))
        }

        /** Mostra/atualiza a notificação do leitor de áudio. */
        fun showMedia(context: Context) {
            // Já a correr (ex.: faixa seguinte com o ecrã apagado): só
            // troca a notificação, que o Android não deixa arrancar outra vez
            // um serviço com a app em segundo plano.
            val running = instance
            if (running != null) {
                running.showForeground(true, null, null)
                return
            }
            start(context, Intent(context, KeepAliveService::class.java).putExtra("media", true))
        }

        /** A música acabou: volta à das transferências ou para o serviço. */
        fun mediaClosed(context: Context) {
            val title = downloadTitle
            if (title != null) {
                update(context, title, downloadText ?: "")
            } else {
                context.stopService(Intent(context, KeepAliveService::class.java))
            }
        }
    }

    private var wake: PowerManager.WakeLock? = null
    private var wifi: WifiManager.WifiLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Botões da notificação do leitor (anterior, pausa, seguinte, fechar).
        val action = intent?.action
        if (action != null && action.startsWith("media.")) {
            val controls = MediaControls.session?.controller?.transportControls
            when (action) {
                "media.toggle" -> if (MediaControls.playing) controls?.pause() else controls?.play()
                "media.next" -> controls?.skipToNext()
                "media.previous" -> controls?.skipToPrevious()
                "media.stop" -> controls?.stop()
            }
            if (!MediaControls.active && downloadTitle == null) {
                stopSelf()
                return START_NOT_STICKY
            }
        }
        val media = MediaControls.active &&
            (intent?.getBooleanExtra("media", false) == true || action != null)
        instance = this
        showForeground(media, intent?.getStringExtra("title"), intent?.getStringExtra("text"))
        running = true
        lock()
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        running = false
        if (instance === this) instance = null
        try { wake?.release() } catch (_: Exception) {}
        try { wifi?.release() } catch (_: Exception) {}
        wake = null
        wifi = null
        super.onDestroy()
    }

    /** CPU e Wi-Fi ligados com o ecrã apagado (a gravação não pode parar). */
    private fun lock() {
        try {
            if (wake == null) {
                val power = getSystemService(Context.POWER_SERVICE) as PowerManager
                wake = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "global_iptv:gravar").apply {
                    setReferenceCounted(false)
                    acquire()
                }
            }
            if (wifi == null) {
                val manager = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                @Suppress("DEPRECATION")
                wifi = manager.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "global_iptv:gravar").apply {
                    setReferenceCounted(false)
                    acquire()
                }
            }
        } catch (_: Exception) {
        }
    }

    fun showForeground(media: Boolean, title: String?, text: String?) {
        val notification = if (media) {
            buildMedia()
        } else {
            build(title ?: downloadTitle ?: "GLOBAL IPTV", text ?: downloadText ?: "")
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(
                    ID,
                    notification,
                    if (media) {
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
                    } else {
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
                    },
                )
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && media) {
                startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
            } else {
                startForeground(ID, notification)
            }
        } catch (_: Exception) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(ID, notification)
        }
    }

    private fun mediaAction(name: String, code: Int): PendingIntent =
        PendingIntent.getService(
            this,
            code,
            Intent(this, KeepAliveService::class.java).setAction(name),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    /** Notificação de música (aparece também no ecrã de bloqueio). */
    private fun buildMedia(): Notification {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            manager.getNotificationChannel(MEDIA_CHANNEL) == null
        ) {
            manager.createNotificationChannel(
                NotificationChannel(MEDIA_CHANNEL, "Música e audiolivros", NotificationManager.IMPORTANCE_LOW).apply {
                    setShowBadge(false)
                },
            )
        }
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val playing = MediaControls.playing
        val style = androidx.media.app.NotificationCompat.MediaStyle()
            .setShowActionsInCompactView(*(if (MediaControls.live) intArrayOf(0, 1) else intArrayOf(0, 1, 2)))
        MediaControls.session?.sessionToken?.let { style.setMediaSession(it) }
        val builder = NotificationCompat.Builder(this, MEDIA_CHANNEL)
            .setContentTitle(MediaControls.title)
            .setContentText(MediaControls.artist)
            .setLargeIcon(MediaControls.art)
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentIntent(open)
            .setDeleteIntent(mediaAction("media.stop", 14))
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOnlyAlertOnce(true)
            .setOngoing(playing)
        if (!MediaControls.live) {
            builder.addAction(android.R.drawable.ic_media_previous, "Anterior", mediaAction("media.previous", 11))
        }
        builder.addAction(
                if (playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
                if (playing) "Pausa" else "Tocar",
                mediaAction("media.toggle", 12),
            )
        if (!MediaControls.live) {
            builder.addAction(android.R.drawable.ic_media_next, "Seguinte", mediaAction("media.next", 13))
        }
        return builder
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Fechar", mediaAction("media.stop", 15))
            .setStyle(style)
            .build()
    }

    private fun build(title: String, text: String): Notification {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            manager.getNotificationChannel(CHANNEL) == null
        ) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Gravações e transferências", NotificationManager.IMPORTANCE_LOW),
            )
        }
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentIntent(open)
            .setOngoing(true)
            .build()
    }
}
