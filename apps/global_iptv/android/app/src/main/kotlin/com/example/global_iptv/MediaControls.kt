package com.example.global_iptv

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.SystemClock
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.MediaSessionCompat
import android.support.v4.media.session.PlaybackStateCompat
import io.flutter.plugin.common.MethodChannel

/**
 * Controlos do leitor de áudio fora da app: ecrã de bloqueio, notificação,
 * botões dos auscultadores/Bluetooth e relógio. O Dart manda o estado
 * ("update") e recebe os toques ("play", "pause", "next", "previous",
 * "seek", "stop") pelo canal "global_iptv/media".
 */
object MediaControls {
    var channel: MethodChannel? = null
    var session: MediaSessionCompat? = null
        private set

    var title = ""
        private set
    var artist = ""
        private set
    var playing = false
        private set
    var live = false
        private set
    var art: Bitmap? = null
        private set
    private var artPath: String? = null

    val active: Boolean get() = session != null

    private fun send(method: String, args: Any? = null) {
        try {
            channel?.invokeMethod(method, args)
        } catch (_: Exception) {
        }
    }

    private fun ensure(context: Context): MediaSessionCompat {
        session?.let { return it }
        val s = MediaSessionCompat(context.applicationContext, "GlobalIptvAudio")
        s.setCallback(object : MediaSessionCompat.Callback() {
            override fun onPlay() = send("play")
            override fun onPause() = send("pause")
            override fun onSkipToNext() = send("next")
            override fun onSkipToPrevious() = send("previous")
            override fun onStop() = send("stop")
            override fun onSeekTo(pos: Long) = send("seek", pos)
            override fun onFastForward() = send("forward")
            override fun onRewind() = send("rewind")
        })
        s.isActive = true
        session = s
        return s
    }

    /** Estado vindo do Dart: faixa, capa, tempo, a tocar ou em pausa. */
    fun update(context: Context, args: Map<*, *>) {
        val s = ensure(context)
        title = args["title"] as? String ?: ""
        artist = args["artist"] as? String ?: ""
        val album = args["album"] as? String ?: ""
        val duration = (args["duration"] as? Number)?.toLong() ?: 0L
        val position = (args["position"] as? Number)?.toLong() ?: 0L
        val speed = (args["speed"] as? Number)?.toFloat() ?: 1f
        live = args["live"] as? Boolean ?: false
        val wasPlaying = playing
        playing = args["playing"] as? Boolean ?: false
        val cover = args["cover"] as? String
        if (cover != artPath) {
            artPath = cover
            art = cover?.let { decode(it) }
        }

        val meta = MediaMetadataCompat.Builder()
            .putString(MediaMetadataCompat.METADATA_KEY_TITLE, title)
            .putString(MediaMetadataCompat.METADATA_KEY_ARTIST, artist)
            .putString(MediaMetadataCompat.METADATA_KEY_ALBUM, album)
            .putLong(MediaMetadataCompat.METADATA_KEY_DURATION, duration)
        art?.let { meta.putBitmap(MediaMetadataCompat.METADATA_KEY_ALBUM_ART, it) }
        s.setMetadata(meta.build())

        val actions = PlaybackStateCompat.ACTION_PLAY or
            PlaybackStateCompat.ACTION_PAUSE or
            PlaybackStateCompat.ACTION_PLAY_PAUSE or
            PlaybackStateCompat.ACTION_STOP or
            (if (live) 0L else PlaybackStateCompat.ACTION_SKIP_TO_NEXT or
            PlaybackStateCompat.ACTION_SKIP_TO_PREVIOUS or
            PlaybackStateCompat.ACTION_SEEK_TO or
            PlaybackStateCompat.ACTION_FAST_FORWARD or
            PlaybackStateCompat.ACTION_REWIND)
        s.setPlaybackState(
            PlaybackStateCompat.Builder()
                .setActions(actions)
                .setState(
                    if (playing) PlaybackStateCompat.STATE_PLAYING else PlaybackStateCompat.STATE_PAUSED,
                    position,
                    if (playing) speed else 0f,
                    SystemClock.elapsedRealtime(),
                )
                .build(),
        )
        if (playing && !wasPlaying) {
            requestFocus(context)
        }
        KeepAliveService.showMedia(context)
    }

    /** O leitor fechou: tira a notificação e larga a sessão. */
    fun release(context: Context) {
        abandonFocus(context)
        session?.let {
            it.isActive = false
            it.release()
        }
        session = null
        playing = false
        live = false
        art = null
        artPath = null
        KeepAliveService.mediaClosed(context)
    }

    /** Capa reduzida (o ecrã de bloqueio não precisa de mais de 512 px). */
    private fun decode(path: String): Bitmap? = try {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= 512 && bounds.outHeight / (sample * 2) >= 512) {
            sample *= 2
        }
        BitmapFactory.decodeFile(path, BitmapFactory.Options().apply { inSampleSize = sample })
    } catch (_: Exception) {
        null
    }

    // --- Foco de áudio: chamada, outra app a tocar, auscultadores tirados ---

    private var focus: AudioFocusRequest? = null
    private var pausedByFocus = false
    private var noisyRegistered = false

    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        when (change) {
            AudioManager.AUDIOFOCUS_LOSS -> {
                pausedByFocus = false
                send("pause")
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                if (playing) {
                    pausedByFocus = true
                    send("pause")
                }
            }
            AudioManager.AUDIOFOCUS_GAIN -> {
                if (pausedByFocus) {
                    pausedByFocus = false
                    send("play")
                }
            }
        }
    }

    private val noisy = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == AudioManager.ACTION_AUDIO_BECOMING_NOISY) send("pause")
        }
    }

    private fun requestFocus(context: Context) {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val request = focus ?: AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                            .build(),
                    )
                    .setOnAudioFocusChangeListener(focusListener)
                    .build()
                focus = request
                audio.requestAudioFocus(request)
            } else {
                @Suppress("DEPRECATION")
                audio.requestAudioFocus(focusListener, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN)
            }
        } catch (_: Exception) {
        }
        if (!noisyRegistered) {
            try {
                val filter = IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    context.applicationContext.registerReceiver(noisy, filter, Context.RECEIVER_NOT_EXPORTED)
                } else {
                    context.applicationContext.registerReceiver(noisy, filter)
                }
                noisyRegistered = true
            } catch (_: Exception) {
            }
        }
    }

    private fun abandonFocus(context: Context) {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                focus?.let { audio.abandonAudioFocusRequest(it) }
            } else {
                @Suppress("DEPRECATION")
                audio.abandonAudioFocus(focusListener)
            }
        } catch (_: Exception) {
        }
        if (noisyRegistered) {
            try {
                context.applicationContext.unregisterReceiver(noisy)
            } catch (_: Exception) {
            }
            noisyRegistered = false
        }
    }
}
